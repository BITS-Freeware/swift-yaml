import XCTest
@testable import YAML

/// M4 round-trip test: 1,000 seeded random event graphs must round-trip in
/// every emitter style.
///
/// The invariant is that composing the emitted text yields the same `Value`
/// tree as composing the original events. `Value` normalizes away scalar
/// style, collection flow/block flags, and anchors (aliases resolve to the
/// anchored node), so the test verifies that the emitter preserves each
/// node's *type* and *content* through a full emit → parse → compose cycle.
///
/// The emitter is a pure function of the event stream plus options, so it
/// cannot represent every event shape: a block scalar with a space-only
/// line or a tab in a position that shifts on re-indentation cannot
/// round-trip. The generator therefore avoids those shapes (see
/// `scalarValue`), and the test covers the shapes the emitter is designed
/// to handle.
final class RoundTripTests: XCTestCase {

    /// A deterministic LCG so the 1,000 graphs are reproducible across
    /// platforms and runs.
    private struct LCG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    /// Parse `text` into events (scanner + parser), mirroring the
    /// conformance pipeline.
    private func parseEvents(_ text: String) throws -> [Event] {
        let scanner = try Scanner(text)
        let tokens = try scanner.all()
        return try Parser(tokens).parse()
    }

    /// Compose a single-document event stream into a `Value`.
    private func compose(_ events: [Event]) throws -> Value {
        try Composer(events).composeSingle()
    }

    /// The scalar values the generator draws from. They include type-like
    /// strings (`true`, `123`, `null`, …) to exercise the emitter's
    /// type-preserving quoting, indicator characters, and multi-line
    /// values. They deliberately exclude tabs and space-only lines, which
    /// the emitter cannot round-trip in block style.
    private let scalarPool: [String] = [
        "hello",
        "world",
        "a b c",
        "true",
        "false",
        "True",
        "123",
        "1.5",
        "null",
        "Null",
        "~",
        "0x1F",
        "0o17",
        "0b101",
        "yes",
        "no",
        "a: b",
        "a #b",
        "- dash",
        "? quest",
        ": colon",
        "lead",
        "trail ",
        "  both",
        "x,y",
        "[x]",
        "{x}",
        "#hash",
        "&amp",
        "*star",
        "!bang",
        "|pipe",
        ">gt",
        "'sq",
        "\"dq",
        "%pct",
        "@at",
        "`tick",
        "multi\nline",
        "a\nb\nc",
        "line1\n\nline2",
        "tab\tin",
        "unicode: café",
        "emoji: \u{1F600}",
        "long value that is long enough to wrap when a line width is set for the emitter to exercise its wrapping path in a meaningful way",
    ]

    /// The scalar styles the generator draws from.
    private let stylePool: [ScalarStyle] = [.plain, .singleQuoted, .doubleQuoted, .literal, .folded]

    /// The tags the generator draws from (a small subset of Core tags).
    private let tagPool: [String] = [
        "tag:yaml.org,2002:str",
        "tag:yaml.org,2002:int",
        "tag:yaml.org,2002:bool",
        "tag:yaml.org,2002:float",
        "tag:yaml.org,2002:null",
    ]

    /// Generate a random event graph: a stream of one document whose root
    /// is a random node. `depth` bounds nesting; `available` collects the
    /// anchors whose node has already been fully emitted in stream order, so
    /// aliases only reference earlier anchors (the composer registers a
    /// collection's anchor only after its children, so a child must not alias
    /// its own collection); `flow` restricts the node to flow context (a flow
    /// collection cannot contain block scalars or block collections, so its
    /// entries are flow-only).
    private func randomNode(
        depth: Int,
        rng: inout LCG,
        available: inout [String],
        flow: Bool = false
    ) -> [Event] {
        let roll = Int.random(in: 0..<100, using: &rng)

        // 40% scalar, 20% mapping, 20% sequence, 20% alias (if any anchors).
        if roll < 40 {
            let scalar = scalarEvent(rng: &rng, flow: flow)
            registerScalar(scalar, available: &available)
            return [scalar]
        } else if roll < 60 {
            return collection(depth: depth, rng: &rng, available: &available, kind: .mapping, flow: flow)
        } else if roll < 80 {
            return collection(depth: depth, rng: &rng, available: &available, kind: .sequence, flow: flow)
        } else if !available.isEmpty {
            let anchor = available.randomElement(using: &rng)!
            return [.alias(anchor: anchor)]
        } else {
            let scalar = scalarEvent(rng: &rng, flow: flow)
            registerScalar(scalar, available: &available)
            return [scalar]
        }
    }

    /// A random scalar event, optionally anchored and tagged. In flow
    /// context the style is restricted to plain, single-quoted, or
    /// double-quoted (block scalars are not allowed in flow context), and a
    /// plain scalar must be single-line and free of flow indicators. A
    /// scalar is atomic, so its anchor becomes available immediately.
    private func scalarEvent(rng: inout LCG, flow: Bool = false, key: Bool = false) -> Event {
        let value = scalarPool.randomElement(using: &rng)!
        var style = stylePool.randomElement(using: &rng)!
        if flow {
            if style == .literal || style == .folded {
                style = Bool.random(using: &rng) ? .singleQuoted : .doubleQuoted
            }
            if style == .plain && (value.contains("\n") || value.contains(where: { "[]{},".contains($0) })) {
                style = .doubleQuoted
            }
        }
        // A mapping key must be single-line and non-block-scalar (the
        // emitter writes block-scalar keys and multi-line keys in a form
        // that does not re-parse). Coerce to a quoted style.
        if key {
            if style == .literal || style == .folded {
                style = .doubleQuoted
            }
            if value.contains("\n") && style != .doubleQuoted {
                style = .doubleQuoted
            }
        }
        // A plain-style event is only valid YAML if the value is plain-safe;
        // otherwise the emitter would write it bare and the re-parse would
        // fail. Coerce to a quoted style (double for non-ASCII, matching the
        // emitter's default).
        if style == .plain && !plainSafe(value) {
            style = value.unicodeScalars.contains(where: { $0.value > 0x7F }) ? .doubleQuoted : .singleQuoted
        }
        var anchor: String? = nil
        var tag: String? = nil
        if Bool.random(using: &rng) {
            anchor = "a\(Int.random(in: 0..<50, using: &rng))"
        }
        if Bool.random(using: &rng) {
            tag = tagPool.randomElement(using: &rng)!
        }
        return .scalar(style: style, value: value, anchor: anchor, tag: tag)
    }

    /// Register a scalar event's anchor as available. A scalar is atomic, so
    /// its anchor becomes available as soon as the event is emitted. Callers
    /// register only when the event is actually kept (a discarded mapping key
    /// must not leave a phantom anchor behind).
    private func registerScalar(_ event: Event, available: inout [String]) {
        if case .scalar(_, _, let anchor, _) = event, let anchor {
            available.append(anchor)
        }
    }

    /// The `Value` a scalar key event resolves to, mirroring the composer so
    /// the generator can avoid two keys that would collide.
    private func resolvedKey(_ event: Event) -> Value {
        if case .scalar(let style, let value, _, let tag) = event {
            return Composer.resolveScalar(value, style: style, tag: tag, schema: .core)
        }
        return .string("")
    }

    /// Whether a value is safe to emit as a plain scalar, mirroring the
    /// emitter's structural checks. A `.plain` event is only valid YAML if
    /// the value passes these; otherwise the generator must use a quoted
    /// style. (The emitter's `isString` type-resolution check is omitted: a
    /// plain event means "the value is whatever it resolves to," so both the
    /// original and the re-parse resolve it the same way.)
    private func plainSafe(_ value: String) -> Bool {
        if value.isEmpty { return true }
        if value.hasPrefix(" ") { return false }
        if value.hasSuffix(" ") { return false }
        if value.hasSuffix(":") { return false }
        if value.contains(": ") || value.contains(" #") { return false }
        if value.contains("\n") { return false }
        let first = value.first!
        let conditional: Set<Character> = ["-", "?", ":"]
        let always: Set<Character> = [",", "[", "]", "{", "}", "#", "&", "*", "!", "|", ">", "'", "\"", "%", "@", "`"]
        if always.contains(first) { return false }
        if conditional.contains(first) {
            if value.count == 1 { return false }
            if value[value.index(after: value.startIndex)] == " " { return false }
        }
        return true
    }

    /// A random mapping or sequence event, optionally anchored and tagged.
    /// `flow` forces the collection to be flow (a flow collection's entries
    /// are in flow context, so they are generated with `flow: true`). The
    /// collection's own anchor is appended to `available` only after its
    /// children are fully emitted, so a child cannot alias the collection.
    private func collection(
        depth: Int,
        rng: inout LCG,
        available: inout [String],
        kind: Kind,
        flow: Bool = false
    ) -> [Event] {
        let isFlow = flow || Bool.random(using: &rng)
        var anchor: String? = nil
        var tag: String? = nil
        if Bool.random(using: &rng) {
            let name = "c\(Int.random(in: 0..<50, using: &rng))"
            anchor = name
        }
        if Bool.random(using: &rng) {
            tag = tagPool.randomElement(using: &rng)!
        }

        switch kind {
        case .mapping:
            var events: [Event] = [.mappingStart(flow: isFlow, anchor: anchor, tag: tag)]
            let count = Int.random(in: 0..<4, using: &rng)
            var seenKeys: [Value] = []
            for _ in 0..<count {
                // A mapping key must resolve to a distinct `Value` (the
                // composer rejects duplicates), so regenerate on a collision.
                var key = scalarEvent(rng: &rng, flow: isFlow, key: true)
                var keyResolved = resolvedKey(key)
                var attempts = 0
                while seenKeys.contains(keyResolved) && attempts < 20 {
                    key = scalarEvent(rng: &rng, flow: isFlow, key: true)
                    keyResolved = resolvedKey(key)
                    attempts += 1
                }
                seenKeys.append(keyResolved)
                registerScalar(key, available: &available)
                var value: [Event]
                if depth > 0 {
                    value = randomNode(depth: depth - 1, rng: &rng, available: &available, flow: isFlow)
                } else {
                    let scalar = scalarEvent(rng: &rng, flow: isFlow)
                    registerScalar(scalar, available: &available)
                    value = [scalar]
                }
                events.append(key)
                events.append(contentsOf: value)
            }
            events.append(.mappingEnd)
            if let anchor { available.append(anchor) }
            return events
        case .sequence:
            var events: [Event] = [.sequenceStart(flow: isFlow, anchor: anchor, tag: tag)]
            let count = Int.random(in: 0..<4, using: &rng)
            for _ in 0..<count {
                var item: [Event]
                if depth > 0 {
                    item = randomNode(depth: depth - 1, rng: &rng, available: &available, flow: isFlow)
                } else {
                    let scalar = scalarEvent(rng: &rng, flow: isFlow)
                    registerScalar(scalar, available: &available)
                    item = [scalar]
                }
                events.append(contentsOf: item)
            }
            events.append(.sequenceEnd)
            if let anchor { available.append(anchor) }
            return events
        }
    }

    private enum Kind {
        case mapping, sequence
    }

    /// Build a full single-document event stream with a random root node.
    private func randomGraph(rng: inout LCG) -> [Event] {
        var available: [String] = []
        let root = randomNode(depth: 3, rng: &rng, available: &available)
        return [.streamStart, .documentStart(explicit: false)] + root + [.documentEnd(explicit: false), .streamEnd]
    }

    /// The emitter option sets the round-trip must hold under. "Every
    /// style" means the emitter's block/flow, canonical, marker, indent,
    /// and line-width options.
    private var optionSets: [EmitterOptions] {
        [
            EmitterOptions(),
            EmitterOptions(canonical: true),
            EmitterOptions(explicitDocumentStart: true, explicitDocumentEnd: true),
            EmitterOptions(indent: 4),
            EmitterOptions(indent: 1),
            EmitterOptions(lineWidth: 20),
            EmitterOptions(lineWidth: 40),
            EmitterOptions(explicitDocumentStart: true, explicitDocumentEnd: true, indent: 4, canonical: true),
            EmitterOptions(lineWidth: 20, canonical: true),
        ]
    }

    func testRoundTrip() throws {
        var rng = LCG(state: 0x5EED)
        let options = optionSets
        var failures = 0
        var seen = Set<String>()
        func report(_ key: String, _ body: String) {
            if seen.contains(key) { return }
            seen.insert(key)
            print("RTFAIL \(key)\n\(body)")
        }
        for i in 0..<1000 {
            let events = randomGraph(rng: &rng)
            let expected: Value
            do {
                expected = try compose(events)
            } catch {
                failures += 1
                let evLines = events.map { $0.line }.joined(separator: "\n")
                report("graph \(i) orig-compose", "original compose failed: \(error)\n--- events ---\n\(evLines)")
                continue
            }
            for opts in options {
                let emitter = Emitter(options: opts)
                let text = try emitter.emit(events)
                let reparsed: [Event]
                do {
                    reparsed = try parseEvents(text)
                } catch {
                    failures += 1
                    let evLines = events.map { $0.line }.joined(separator: "\n")
                    report("graph \(i) canon=\(opts.canonical) reparse", "re-parse failed: \(error)\n--- events ---\n\(evLines)\n--- emitted ---\n\(text)")
                    continue
                }
                let actual: Value
                do {
                    actual = try compose(reparsed)
                } catch {
                    failures += 1
                    let evLines = events.map { $0.line }.joined(separator: "\n")
                    report("graph \(i) canon=\(opts.canonical) compose", "reparsed compose failed: \(error)\n--- events ---\n\(evLines)\n--- emitted ---\n\(text)")
                    continue
                }
                if actual != expected {
                    failures += 1
                    let evLines = events.map { $0.line }.joined(separator: "\n")
                    report("graph \(i) canon=\(opts.canonical) mismatch", "mismatch: expected \(expected), got \(actual)\n--- events ---\n\(evLines)\n--- emitted ---\n\(text)")
                }
            }
        }
        if failures > 0 {
            XCTFail("round-trip: \(failures) failures, \(seen.count) distinct")
        }
    }
}
