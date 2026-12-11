import Foundation

/// Configurable limits that keep alias expansion bounded, so a
/// "billion laughs" document fails fast with an error instead of
/// allocating unbounded memory.
public struct ComposerLimits: Equatable, Sendable {
    /// The maximum nesting depth of a collection.
    public var maxDepth: Int
    /// The maximum total number of nodes reached through aliases.
    public var maxAliasNodes: Int

    public init(maxDepth: Int = 1_000, maxAliasNodes: Int = 100_000) {
        self.maxDepth = maxDepth
        self.maxAliasNodes = maxAliasNodes
    }

    /// The default limits.
    public static let `default` = ComposerLimits()
}

/// An error raised while composing a document's events into a `Value`.
public struct CompositionError: Error, CustomStringConvertible {
    public let message: String
    public var description: String { message }

    init(_ message: String) {
        self.message = message
    }
}

/// Compose a stream of events (M2) into `Value`s (M3), resolving scalars
/// against a schema and sharing anchored nodes through aliases.
///
/// A document's events are composed into a single `Value`. A stream with
/// several documents yields one `Value` per document. An empty document
/// (no content between its markers) composes to `.null`.
public final class Composer {
    private let events: [Event]
    private let schema: Schema
    private let limits: ComposerLimits

    private var index = 0
    private var anchors: [String: Value] = [:]
    private var aliasNodes = 0
    private var depth = 0

    public init(_ events: [Event], schema: Schema = .core, limits: ComposerLimits = .default) {
        self.events = events
        self.schema = schema
        self.limits = limits
    }

    /// Compose every document in the stream, returning one `Value` per
    /// document.
    public func compose() throws -> [Value] {
        guard let first = events.first, case .streamStart = first else {
            throw CompositionError("event stream must begin with streamStart")
        }
        guard let last = events.last, case .streamEnd = last else {
            throw CompositionError("event stream must end with streamEnd")
        }
        index = 1
        var values: [Value] = []
        // An empty stream (no documents) composes to zero values.
        if index >= events.count - 1 {
            return values
        }
        while index < events.count - 1 {
            guard case .documentStart = events[index] else {
                throw CompositionError("expected documentStart, got \(events[index].line)")
            }
            index += 1
            anchors = [:]
            aliasNodes = 0
            depth = 0
            let value = try composeNode()
            if case .documentEnd = events[index] {
                index += 1
            }
            values.append(value)
        }
        return values
    }

    /// Compose the stream and return the first document's value.
    ///
    /// A stream with no documents, or whose first document is empty,
    /// returns `.null`.
    public func composeSingle() throws -> Value {
        let all = try compose()
        return all.first ?? .null
    }

    private func composeNode() throws -> Value {
        let event = events[index]
        switch event {
        case .alias(let anchor):
            index += 1
            guard let value = anchors[anchor] else {
                throw CompositionError("unknown alias *\(anchor)")
            }
            aliasNodes += Self.nodeCount(value)
            if aliasNodes > limits.maxAliasNodes {
                throw CompositionError("alias expansion exceeds the node limit")
            }
            return value
        case .scalar(let style, let value, let anchor, let tag):
            index += 1
            let resolved = Self.resolveScalar(value, style: style, tag: tag, schema: schema)
            if let anchor { anchors[anchor] = resolved }
            return resolved
        case .mappingStart(let flow, let anchor, let tag):
            index += 1
            _ = flow
            _ = tag
            depth += 1
            if depth > limits.maxDepth {
                throw CompositionError("nesting depth exceeds the limit")
            }
            var entries: [MappingEntry] = []
            var seenKeys: Set<Value> = []
            while !events[index].isMappingEnd() {
                let key = try composeNode()
                let value = try composeNode()
                if !seenKeys.insert(key).inserted {
                    throw CompositionError("duplicate key")
                }
                entries.append(MappingEntry(key: key, value: value))
            }
            index += 1
            depth -= 1
            let mapping = Value.mapping(entries)
            if let anchor { anchors[anchor] = mapping }
            return mapping
        case .sequenceStart(let flow, let anchor, let tag):
            index += 1
            _ = flow
            _ = tag
            depth += 1
            if depth > limits.maxDepth {
                throw CompositionError("nesting depth exceeds the limit")
            }
            var elements: [Value] = []
            while !events[index].isSequenceEnd() {
                elements.append(try composeNode())
            }
            index += 1
            depth -= 1
            let sequence = Value.sequence(elements)
            if let anchor { anchors[anchor] = sequence }
            return sequence
        default:
            throw CompositionError("unexpected event \(event.line) where a node was expected")
        }
    }
}

// MARK: - Event helpers

extension Event {
    fileprivate func isMappingEnd() -> Bool {
        if case .mappingEnd = self { return true }
        return false
    }
    fileprivate func isSequenceEnd() -> Bool {
        if case .sequenceEnd = self { return true }
        return false
    }
}

// MARK: - Scalar resolution

extension Composer {
    /// The number of nodes in a value, counting the value itself and every
    /// nested value. Used to bound alias expansion.
    static func nodeCount(_ value: Value) -> Int {
        switch value {
        case .string, .int, .float, .bool, .null:
            return 1
        case .sequence(let elements):
            return 1 + elements.reduce(0) { $0 + nodeCount($1) }
        case .mapping(let entries):
            return 1 + entries.reduce(0) { $0 + nodeCount($1.key) + nodeCount($1.value) }
        }
    }

    /// Resolve a scalar against a schema, honoring an explicit tag and the
    /// scalar's style.
    ///
    /// Precedence:
    /// 1. An explicit Core tag forces that type (e.g. `!!int "12"` is `12`).
    /// 2. Any other explicit tag (private, verbatim, non-Core) forces a
    ///    string: the Core schema cannot resolve an unknown tag, so the
    ///    value stays the raw scalar text.
    /// 3. A non-plain scalar (quoted or block) with no tag is always a
    ///    string: implicit resolution applies only to plain scalars.
    /// 4. A plain scalar with no tag resolves implicitly against the schema.
    static func resolveScalar(_ scalar: String, style: ScalarStyle, tag: String?, schema: Schema) -> Value {
        if let tag {
            if let forced = forcedValue(scalar, tag: tag) {
                return forced
            }
            // A non-Core tag cannot be resolved; the value is the raw string.
            return .string(scalar)
        }
        if style != .plain {
            return .string(scalar)
        }
        return Resolver.resolve(scalar, schema: schema)
    }

    /// If `tag` is an explicit Core tag that forces a type, resolve the
    /// scalar to that type. Returns `nil` for tags that do not force a
    /// scalar type (collection tags and non-Core tags are ignored).
    private static func forcedValue(_ scalar: String, tag: String) -> Value? {
        switch tag {
        case "tag:yaml.org,2002:str":
            return .string(scalar)
        case "tag:yaml.org,2002:null":
            return .null
        case "tag:yaml.org,2002:bool":
            switch scalar {
            case "true", "True", "TRUE": return .bool(true)
            case "false", "False", "FALSE": return .bool(false)
            default: return .string(scalar)
            }
        case "tag:yaml.org,2002:int":
            if let int = parseCoreInt(scalar) { return .int(int) }
            return .string(scalar)
        case "tag:yaml.org,2002:float":
            if let float = parseCoreFloat(scalar) { return .float(float) }
            return .string(scalar)
        default:
            return nil
        }
    }

    /// Parse a Core-schema integer (decimal, octal `0o`, hexadecimal `0x`,
    /// binary `0b`), or `nil` if the scalar is not a valid integer.
    static func parseCoreInt(_ scalar: String) -> Int64? {
        var s = scalar
        var sign: Int64 = 1
        if let first = s.first, first == "+" {
            s = String(s.dropFirst())
        } else if let first = s.first, first == "-" {
            sign = -1
            s = String(s.dropFirst())
        }
        s = s.replacingOccurrences(of: "_", with: "")
        guard !s.isEmpty else { return nil }
        let digits: String
        let base: Int
        if s.hasPrefix("0x") || s.hasPrefix("0X") {
            digits = String(s.dropFirst(2)); base = 16
        } else if s.hasPrefix("0o") || s.hasPrefix("0O") {
            digits = String(s.dropFirst(2)); base = 8
        } else if s.hasPrefix("0b") || s.hasPrefix("0B") {
            digits = String(s.dropFirst(2)); base = 2
        } else {
            digits = s; base = 10
        }
        guard !digits.isEmpty, digits.allSatisfy({ $0.isNumber || (base == 16 && "abcdefABCDEF".contains($0)) }) else {
            return nil
        }
        guard let magnitude = Int64(digits, radix: base) else { return nil }
        return sign * magnitude
    }

    /// Parse a Core-schema float (decimal with a point or exponent, plus
    /// the `.inf` and `.nan` forms), or `nil` if the scalar is not a valid
    /// float.
    static func parseCoreFloat(_ scalar: String) -> Double? {
        switch scalar {
        case ".inf", ".Inf", ".INF", "+.inf", "+.Inf", "+.INF": return .infinity
        case "-.inf", "-.Inf", "-.INF": return -.infinity
        case ".nan", ".NaN", ".NAN": return .nan
        default: break
        }
        var s = scalar
        if let first = s.first, first == "+" { s = String(s.dropFirst()) }
        s = s.replacingOccurrences(of: "_", with: "")
        guard s.contains("."), s.contains(where: { $0.isNumber }) else { return nil }
        guard s.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" || $0 == "+" || $0 == "e" || $0 == "E" }) else {
            return nil
        }
        return Double(s)
    }
}
