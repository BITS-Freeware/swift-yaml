import Foundation

/// A parser that turns a scanner token stream into a sequence of `Event`s,
/// matching the YAML 1.2.2 event model and the yaml-test-suite `test.event`
/// oracle (produced by `YAML::PP::Common::event_to_test_suite` with
/// `{ flow => 1 }`).
///
/// The parser is a recursive descent over the flat token stream. It handles:
/// - document boundaries (implicit and explicit `---` / `...`);
/// - scalar, alias, and collection nodes with optional anchor and tag;
/// - tag resolution against `%TAG` directives (per-document scoping);
/// - null values (an absent mapping value or sequence entry).
public final class Parser {
    private let tokens: [Token]
    private var index = 0
    /// `%TAG` directive prefixes, keyed by handle, scoped to the current
    /// document. Reset at each document boundary.
    private var tagDirectives: [String: String] = [:]
    /// Whether we are currently inside a document.
    private var inDoc = false
    /// Whether any document or content has been seen yet.
    private var documentSeen = false
    private var directivesSeen = false
    private var versionSeen = false
    /// Whether the current document's root node has been parsed. A document
    /// may contain exactly one root node.
    private var rootParsed = false

    /// Parse a full token stream into events.
    ///
    /// The token stream must begin with `.streamStart` and end with
    /// `.streamEnd` (the scanner always emits both).
    public init(_ tokens: [Token]) {
        self.tokens = tokens
    }

    /// Parse the token stream into a sequence of events.
    public func parse() throws -> [Event] {
        var events: [Event] = []

        // The scanner always emits streamStart first.
        guard let first = peek(), case .streamStart = first else {
            throw ParserError.expectedStreamStart
        }
        advance()
        events.append(.streamStart)

        while let token = peek() {
            switch token {
            case .streamEnd:
                if inDoc {
                    events.append(.documentEnd(explicit: false))
                    inDoc = false
                    resetDirectives()
                }
                advance()
                events.append(.streamEnd)
                if !documentSeen && directivesSeen {
                    // Directives with no document is malformed.
                    throw ParserError.unexpectedToken("directive without document")
                }
                return events

            case .documentStart:
                advance()
                if inDoc {
                    events.append(.documentEnd(explicit: false))
                    inDoc = false
                    resetDirectives()
                }
                inDoc = true
                documentSeen = true
                events.append(.documentStart(explicit: true))
                // Parse the document content (a single root node). An empty
                // explicit document still yields an empty plain-scalar root.
                rootParsed = false
                if let next = peek(), isContentToken(next) {
                    try parseNode(into: &events)
                    rootParsed = true
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                    rootParsed = true
                }

            case .documentEnd:
                advance()
                if inDoc {
                    events.append(.documentEnd(explicit: true))
                    inDoc = false
                    resetDirectives()
                }

            case .versionDirective, .tagDirective:
                // Directives are legal only when no document is open; an
                // explicit document end (`...`) or the implicit end of a
                // document both allow them. A directive while a document is
                // still open is malformed.
                guard !inDoc else {
                    throw ParserError.unexpectedToken("directive after document start")
                }
                directivesSeen = true
                if case .versionDirective = token {
                    guard !versionSeen else {
                        throw ParserError.unexpectedToken("duplicate version directive")
                    }
                    versionSeen = true
                }
                if case .tagDirective(let handle, let prefix) = token {
                    tagDirectives[handle] = prefix
                }
                advance()

            default:
                // A content token. If we are not in a document, this is the
                // implicit start of one. A node must begin here; a structural
                // token (stray `]`, `}`, `blockEnd`, `key`, `value`,
                // `flowEntry`) at this position is a parse error.
                if !inDoc {
                    events.append(.documentStart(explicit: false))
                    inDoc = true
                    documentSeen = true
                    rootParsed = false
                }
                guard isNodeStart(token) else {
                    throw ParserError.unexpectedToken(String(describing: token))
                }
                guard !rootParsed else {
                    throw ParserError.unexpectedToken("document with more than one root node")
                }
                try parseNode(into: &events)
                rootParsed = true
            }
        }

        // If the stream ended without a streamEnd token (should not happen
        // with the scanner), close any open document.
        if inDoc {
            events.append(.documentEnd(explicit: false))
            inDoc = false
        }
        events.append(.streamEnd)
        return events
    }

    // MARK: - Node parsing

    /// Parse a single node (scalar, alias, or collection) and append its
    /// events to `events`.
    ///
    /// A node is:
    /// - an alias: `alias` token;
    /// - a scalar: optional `anchor`, optional `tag`, then `scalar`;
    /// - a collection: optional `anchor`, optional `tag`, then a
    ///   `blockMappingStart` / `blockSequenceStart` / `flowMappingStart` /
    ///   `flowSequenceStart` and its matching end.
    private func parseNode(into events: inout [Event], anchor preAnchor: String? = nil, tag preTag: String? = nil) throws {
        // Optional anchor and tag, in either order. The scanner emits them in
        // source order, so `!!str &a` yields a tag token before the anchor
        // token; the spec allows both orderings.
        let (anchor, tag) = try readAnchorTag(preAnchor: preAnchor, preTag: preTag)

        // An anchor or tag attached to an alias is invalid: the anchor
        // and tag refer to the referenced node, not to the alias itself.
        if (anchor != nil || tag != nil), case .alias = peek() {
            throw ParserError.unexpectedToken("anchor or tag on alias")
        }

        // The node itself. If an anchor or tag was present but no node
        // token follows (e.g. `a: &anchor`), the node is a null scalar.
        if let next = peek(), !isNodeStart(next) {
            if anchor != nil || tag != nil {
                events.append(.scalar(style: .plain, value: "", anchor: anchor, tag: tag))
                return
            }
            throw ParserError.unexpectedToken(String(describing: next))
        }
        switch peek() {
        case .alias(let a):
            advance()
            events.append(.alias(anchor: a))

        case .scalar(let value, let style):
            advance()
            events.append(.scalar(style: style, value: value, anchor: anchor, tag: tag))

        case .blockMappingStart:
            advance()
            events.append(.mappingStart(flow: false, anchor: anchor, tag: tag))
            try parseBlockMappingBody(into: &events)
            events.append(.mappingEnd)

        case .flowMappingStart:
            advance()
            events.append(.mappingStart(flow: true, anchor: anchor, tag: tag))
            try parseFlowMappingBody(into: &events)
            events.append(.mappingEnd)

        case .blockSequenceStart:
            advance()
            events.append(.sequenceStart(flow: false, anchor: anchor, tag: tag))
            try parseBlockSequenceBody(into: &events, explicit: true)
            events.append(.sequenceEnd)

        case .flowSequenceStart:
            advance()
            events.append(.sequenceStart(flow: true, anchor: anchor, tag: tag))
            try parseFlowSequenceBody(into: &events)
            events.append(.sequenceEnd)

        case .blockEntry:
            // An implicit block sequence: the scanner emits bare `blockEntry`
            // tokens (no `blockSequenceStart`) when a block sequence is a
            // value at the same indent as its mapping key, or a key. Synthesize
            // the sequence start/end around the run of `blockEntry` tokens.
            events.append(.sequenceStart(flow: false, anchor: anchor, tag: tag))
            try parseBlockSequenceBody(into: &events, explicit: false)
            events.append(.sequenceEnd)

        case nil:
            // No node token. All callers guard with `isNodeStart` before
            // calling `parseNode`, so this is a parse error.
            throw ParserError.unexpectedEndOfStream

        default:
            // A non-node token where a node was expected (e.g. a stray
            // structural token). All callers guard with `isNodeStart`, so
            // this is a parse error.
            throw ParserError.unexpectedToken(String(describing: peek()!))
        }
    }

    // MARK: - Mapping bodies

    /// Parse the body of a block mapping (after `blockMappingStart`, before
    /// `blockEnd`).
    ///
    /// The body is a sequence of `key` / node / [`value` / node] groups. An
    /// absent value is a null scalar. An empty key (a `value` token with no
    /// preceding `key` token, e.g. `: a`) is a null key scalar.
    private func parseBlockMappingBody(into events: inout [Event]) throws {
        while let token = peek() {
            if case .blockEnd = token {
                advance()
                return
            }
            if case .key = token {
                advance()
                // The key node.
                try parseNode(into: &events)
                // The value node, or null if absent.
                if case .value = peek() {
                    advance()
                    if let next = peek(), isNodeStart(next) {
                        try parseNode(into: &events)
                    } else {
                        events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                    }
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
            } else if case .value = token {
                // An empty key: a `value` token with no preceding `key`.
                // The key is a null scalar.
                events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                advance()
                // The value node, or null if absent.
                if let next = peek(), isNodeStart(next) {
                    try parseNode(into: &events)
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
            } else {
                // Unexpected token in a block mapping body.
                throw ParserError.unexpectedToken(String(describing: token))
            }
        }
        throw ParserError.unexpectedEndOfStream
    }

    /// Parse the body of a flow mapping (after `flowMappingStart`, before
    /// `flowMappingEnd`).
    ///
    /// The body is a sequence of key/value pairs. A pair is one of:
    /// - A `key` token followed by a key node, then an optional `value`
    ///   token and value node.
    /// - A `value` token with no preceding `key` (an empty key).
    /// - A node token used directly as a key ("compact notation"), e.g.
    ///   `{"key":value}` where the scanner emits the key and value as
    ///   adjacent node tokens with no `key`/`value` tokens between them.
    ///
    /// An absent value is a null scalar. Pairs are separated by `flowEntry`
    /// tokens.
    private func parseFlowMappingBody(into events: inout [Event]) throws {
        while let token = peek() {
            if case .flowMappingEnd = token {
                advance()
                return
            }
            if case .key = token {
                advance()
                // The key node. If the next token is not a node start
                // (e.g. `flowMappingEnd` after a bare `?`, or `value`
                // after `? :`), the key is an empty plain scalar.
                if let next = peek(), isNodeStart(next) {
                    try parseNode(into: &events)
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
                if case .value = peek() {
                    advance()
                    if let next = peek(), isNodeStart(next) {
                        try parseNode(into: &events)
                    } else {
                        events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                    }
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
                // After a parsed entry, the next token must be flowEntry,
                // flowMappingEnd, or a key/value that starts a new entry
                // only after a flowEntry. Anything else is a missing comma.
                if case .flowEntry = peek() {
                    advance()
                } else if let next = peek(), case .key = next {
                    throw ParserError.unexpectedToken("missing comma in flow")
                } else if let next = peek(), case .value = next {
                    throw ParserError.unexpectedToken("missing comma in flow")
                } else if let next = peek(), case .flowMappingEnd = next {
                    // ok: the closing brace is handled by the loop head
                } else {
                    throw ParserError.unexpectedToken("missing comma in flow")
                }
            } else if case .value = token {
                // An empty key: a `value` token with no preceding `key`.
                events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                advance()
                if let next = peek(), isNodeStart(next) {
                    try parseNode(into: &events)
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
                if case .flowEntry = peek() {
                    advance()
                }
            } else if isNodeStart(token) {
                // Compact notation: a node token used directly as a key, with
                // no `key` token emitted by the scanner. Two shapes:
                // - A scalar or alias key: the scanner only omits the `key`
                //   token when its simple key went stale (across a line
                //   break), so a following `value` token is a parse error.
                //   A following `flowEntry` / `flowMappingEnd` means the key
                //   has a null value.
                // - A collection key (e.g. `{{a: b}: c}`): a valid complex
                //   key; a following `value` token introduces its value.
                let isCollection: Bool
                switch token {
                case .flowMappingStart, .flowSequenceStart,
                     .blockMappingStart, .blockSequenceStart:
                    isCollection = true
                default:
                    isCollection = false
                }
                var keyEvents: [Event] = []
                try parseNode(into: &keyEvents)
                events.append(contentsOf: keyEvents)
                if case .value = peek() {
                    if !isCollection {
                        throw ParserError.unexpectedToken("value")
                    }
                    advance()
                    if let next = peek(), isNodeStart(next) {
                        try parseNode(into: &events)
                    } else {
                        events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                    }
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
                if case .flowEntry = peek() {
                    advance()
                }
            } else if case .flowEntry = token {
                // A bare flowEntry (or a double flowEntry) is a null entry.
                advance()
                events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
            } else {
                throw ParserError.unexpectedToken(String(describing: token))
            }
        }
        throw ParserError.unexpectedEndOfStream
    }

    // MARK: - Sequence bodies

    /// Parse the body of a block sequence (after `blockSequenceStart`,
    /// before `blockEnd`).
    ///
    /// The body is a sequence of `blockEntry` / node groups. An absent
    /// entry (a bare `-`) is a null scalar.
    private func parseBlockSequenceBody(into events: inout [Event], explicit: Bool) throws {
        while let token = peek() {
            if case .blockEnd = token {
                if explicit {
                    advance()
                    return
                }
                return
            }
            // An implicit block sequence (bare `blockEntry` tokens, no
            // `blockSequenceStart`) is terminated by the next `key` token
            // (the start of the next mapping entry), the `value` token
            // (the value indicator after the key node), or by `blockEnd`.
            if case .key = token {
                return
            }
            if case .value = token {
                return
            }
            if case .blockEntry = token {
                advance()
                // Entry-level anchor/tag (e.g. `- &a` or `- !!str`) are
                // consumed here so an empty entry becomes a null scalar
                // carrying them, while a real node follows through parseNode.
                var anchor: String?
                var tag: String?
                if case .anchor(let a) = peek() {
                    anchor = a
                    advance()
                }
                if case .tag = peek() {
                    if case .tag(let handle, let suffix) = peek() {
                        tag = try resolveTag(handle: handle, suffix: suffix)
                    }
                    advance()
                }
                // If the next token is another blockEntry, blockEnd, key,
                // value, or end of stream, the entry is null.
                if let next = peek(), !isSequenceItemStart(next) {
                    events.append(.scalar(style: .plain, value: "", anchor: anchor, tag: tag))
                } else {
                    try parseNode(into: &events, anchor: anchor, tag: tag)
                }
            } else {
                throw ParserError.unexpectedToken(String(describing: token))
            }
        }
        throw ParserError.unexpectedEndOfStream
    }

    /// Parse the body of a flow sequence (after `flowSequenceStart`, before
    /// `flowSequenceEnd`).
    ///
    /// The body is a sequence of nodes separated by `flowEntry` tokens. An
    /// absent entry (a bare `,`) is a null scalar. A `key` token signals a
    /// single-pair mapping (e.g. `single: pair` inside a flow sequence).
    private func parseFlowSequenceBody(into events: inout [Event]) throws {
        var sawAnyEntry = false
        while let token = peek() {
            if case .flowSequenceEnd = token {
                advance()
                return
            }
            if !sawAnyEntry, case .flowEntry = token {
                // A flowSequenceStart must be followed by a node, not a
                // bare flowEntry (e.g. `[ , a ]`).
                throw ParserError.unexpectedToken("expected a node after flowSequenceStart")
            }
            if case .key = token {
                // A single-pair mapping inside a flow sequence.
                advance()
                events.append(.mappingStart(flow: true, anchor: nil, tag: nil))
                try parseNode(into: &events)
                if case .value = peek() {
                    advance()
                    if let next = peek(), isNodeStart(next) {
                        try parseNode(into: &events)
                    } else {
                        events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                    }
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
                events.append(.mappingEnd)
                // Consume the separating flowEntry if present.
                if case .flowEntry = peek() {
                    advance()
                }
                continue
            }
            if case .value = token {
                // An empty key inside a flow sequence: a `value` token with
                // no preceding `key` (e.g. `[ : empty key ]`).
                events.append(.mappingStart(flow: true, anchor: nil, tag: nil))
                events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                advance()
                if let next = peek(), isNodeStart(next) {
                    try parseNode(into: &events)
                } else {
                    events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                }
                events.append(.mappingEnd)
                // Consume the separating flowEntry if present.
                if case .flowEntry = peek() {
                    advance()
                }
                continue
            }
            if isNodeStart(token) {
                var nodeEvents: [Event] = []
                try parseNode(into: &nodeEvents)
                if case .value = peek() {
                    // This node is a key in a single-pair mapping
                    // (e.g. `[[b,c]]: d` inside a flow sequence).
                    advance()
                    events.append(.mappingStart(flow: true, anchor: nil, tag: nil))
                    events.append(contentsOf: nodeEvents)
                    if let next = peek(), isNodeStart(next) {
                        try parseNode(into: &events)
                    } else {
                        events.append(.scalar(style: .plain, value: "", anchor: nil, tag: nil))
                    }
                    events.append(.mappingEnd)
                } else {
                    events.append(contentsOf: nodeEvents)
                }
            } else if case .flowEntry = token {
                // A bare flowEntry (or a double flowEntry) is only legal
                // as a single trailing comma before the closing bracket;
                // a double flowEntry is malformed.
                throw ParserError.unexpectedToken("unexpected flow entry separator")
            } else {
                throw ParserError.unexpectedToken(String(describing: token))
            }
            // Consume the separating flowEntry if present.
            if case .flowEntry = peek() {
                advance()
            } else {
                if let next = peek() {
                    if case .flowSequenceEnd = next {} else {
                        throw ParserError.unexpectedToken("missing comma in flow")
                    }
                }
            }
            sawAnyEntry = true
        }
        throw ParserError.unexpectedEndOfStream
    }

    // MARK: - Tag resolution

    /// Resolve a tag token to its full URI, applying `%TAG` directives.
    ///
    /// The scanner reports a tag as `(handle, suffix)` where the handle
    /// includes its terminating `!` (spec 6.5.1): `!!foo` → handle `!!`,
    /// suffix `foo`; `!foo` → handle `!`, suffix `foo`; `!e!foo` → handle
    /// `!e!`, suffix `foo`. A verbatim `!<uri>` tag has `handle == nil` and
    /// the full URI as the suffix.
    ///
    /// - verbatim (`nil` handle): the suffix is the full URI.
    /// - `!!` handle: the default core prefix `tag:yaml.org,2002:` unless a
    ///   `%TAG !!` directive overrides it.
    /// - `!` handle: the private-tag form (`!` + suffix).
    /// - any other handle `H`: requires a `%TAG H` directive in the current
    ///   document; otherwise it is an error (spec 6.5.1: only `!` and `!!`
    ///   are predefined).
    private func resolveTag(handle: String?, suffix: String) throws -> String {
        let decoded = decodeTagEscapes(suffix)
        // A verbatim tag has no handle; the suffix is the full URI.
        guard let handle else { return decoded }

        if handle == "!!" {
            let prefix = tagDirectives["!!"] ?? "tag:yaml.org,2002:"
            return prefix + suffix
        }
        if handle == "!" {
            // Private tag by default, but a %TAG ! directive can override.
            let prefix = tagDirectives["!"] ?? "!"
            return prefix + decoded
        }
        // Any other handle must be declared by a %TAG directive in the
        // current document.
        guard let prefix = tagDirectives[handle] else {
            throw ParserError.undeclaredTagHandle(handle)
        }
        return prefix + decoded
    }

    /// Decode `%XX` percent escapes in a tag suffix.
    private func decodeTagEscapes(_ s: String) -> String {
        guard s.contains("%") else { return s }
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c == "%", s.index(i, offsetBy: 2) < s.endIndex,
               isHex(s[s.index(i, offsetBy: 1)]), isHex(s[s.index(i, offsetBy: 2)]) {
                let hex = String(s[s.index(i, offsetBy: 1)...s.index(i, offsetBy: 2)])
                if let v = UInt8(hex, radix: 16) {
                    out.append(Character(UnicodeScalar(v)))
                    i = s.index(i, offsetBy: 3)
                    continue
                }
            }
            out.append(c)
            i = s.index(after: i)
        }
        return out
    }

    private func isHex(_ c: Character) -> Bool {
        (c >= "0" && c <= "9") || (c >= "a" && c <= "f") || (c >= "A" && c <= "F")
    }

    // MARK: - Token helpers

    private func peek() -> Token? {
        guard index < tokens.count else { return nil }
        return tokens[index]
    }

    private func advance() {
        index += 1
    }

    /// Read an optional anchor and tag token in either order, respecting any
    /// pre-supplied values (a caller that already consumed one of the two
    /// passes it as `preAnchor` / `preTag`). Returns the resolved `(anchor,
    /// tag)` pair. The scanner emits these in source order, so a tag may
    /// precede the anchor; the spec allows both orderings.
    private func readAnchorTag(preAnchor: String?, preTag: String?) throws -> (String?, String?) {
        var anchor = preAnchor
        var tag = preTag
        // Read up to one anchor and one tag, in either order.
        for _ in 0..<2 {
            if anchor == nil, case .anchor(let a) = peek() {
                anchor = a
                advance()
            } else if tag == nil, case .tag(let handle, let suffix) = peek() {
                tag = try resolveTag(handle: handle, suffix: suffix)
                advance()
            } else {
                break
            }
        }
        return (anchor, tag)
    }

    /// Reset the per-document directive state. Directives are scoped to a
    /// single document (spec 9.1), so a new document starts with a clean
    /// slate: no version directive seen, no `%TAG` prefixes.
    private func resetDirectives() {
        versionSeen = false
        tagDirectives = [:]
    }

    /// Whether a token can begin a node (as opposed to being a structural
    /// token like `blockEnd` or `flowEntry`).
    ///
    /// `blockEntry` is included because an implicit block sequence (a block
    /// sequence that is a value at the same indent as its mapping key, or a
    /// key) is signalled by bare `blockEntry` tokens with no
    /// `blockSequenceStart`; `parseNode` synthesizes the sequence around the
    /// run of `blockEntry` tokens.
    private func isNodeStart(_ token: Token) -> Bool {
        switch token {
        case .alias, .scalar, .anchor, .tag,
             .blockMappingStart, .blockSequenceStart,
             .flowMappingStart, .flowSequenceStart,
             .blockEntry:
            return true
        default:
            return false
        }
    }

    /// Whether a token can begin a sequence item, excluding a bare
    /// `blockEntry` (which would start a new implicit sequence, not a node).
    private func isSequenceItemStart(_ token: Token) -> Bool {
        switch token {
        case .alias, .scalar, .anchor, .tag,
             .blockMappingStart, .blockSequenceStart,
             .flowMappingStart, .flowSequenceStart:
            return true
        default:
            return false
        }
    }

    /// Whether a token is a content token (i.e. can begin a document's root
    /// node), as opposed to a document boundary or directive.
    private func isContentToken(_ token: Token) -> Bool {
        isNodeStart(token)
    }
}

/// Errors the parser can raise.
public enum ParserError: Error, Equatable, CustomStringConvertible {
    case expectedStreamStart
    case unexpectedToken(String)
    case unexpectedEndOfStream
    /// A tag handle that is neither a predefined handle (`!`, `!!`) nor
    /// declared by a `%TAG` directive in the current document.
    case undeclaredTagHandle(String)

    public var description: String {
        switch self {
        case .expectedStreamStart:
            return "expected streamStart token"
        case .unexpectedToken(let token):
            return "unexpected token: \(token)"
        case .unexpectedEndOfStream:
            return "unexpected end of token stream"
        case .undeclaredTagHandle(let handle):
            return "undeclared tag handle: \(handle)"
        }
    }
}
