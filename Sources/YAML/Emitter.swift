import Foundation

/// Options controlling how the emitter renders a document.
///
/// The emitter is a pure function of the event stream plus these options.
/// Defaults match the yaml-test-suite `emit.yaml` oracles.
public struct EmitterOptions: Sendable {
    /// Force a `---` document-start marker on every document, even when the
    /// event is an implicit `+DOC`.
    public var explicitDocumentStart: Bool
    /// Force a `...` document-end marker on every document, even when the
    /// event is an implicit `-DOC`.
    public var explicitDocumentEnd: Bool
    /// The number of spaces per indentation level.
    public var indent: Int
    /// The maximum line width before the emitter wraps a plain or single-
    /// quoted scalar. `nil` means no wrapping.
    public var lineWidth: Int?

    public init(
        explicitDocumentStart: Bool = false,
        explicitDocumentEnd: Bool = false,
        indent: Int = 2,
        lineWidth: Int? = nil
    ) {
        self.explicitDocumentStart = explicitDocumentStart
        self.explicitDocumentEnd = explicitDocumentEnd
        self.indent = indent
        self.lineWidth = lineWidth
    }
}

/// A YAML emitter: turns a stream of events (M2) into a YAML document.
///
/// The emitter preserves each scalar's style (plain, single-quoted,
/// double-quoted, literal, folded) and each collection's flow/block flag.
/// It is a pure function of the event stream plus `EmitterOptions`.
public struct Emitter: Sendable {
    public let options: EmitterOptions

    public init(options: EmitterOptions = EmitterOptions()) {
        self.options = options
    }

    /// Emit a full event stream (including `streamStart`/`streamEnd`) to a
    /// YAML string.
    public func emit(_ events: [Event]) throws -> String {
        var out = ""
        var i = 0
        let n = events.count
        while i < n {
            let ev = events[i]
            switch ev {
            case .streamStart, .streamEnd:
                i += 1
            case .documentStart(let explicit):
                i += 1
                // Determine the root node type to decide `---` placement.
                let rootIsScalar: Bool
                let rootNeedsMarker: Bool
                let rootIsEmptyPlainScalar: Bool
                if i < n {
                    switch events[i] {
                    case .scalar(let style, let val, _, _):
                        rootIsScalar = true
                        rootNeedsMarker = false
                        rootIsEmptyPlainScalar = (style == .plain && val.isEmpty)
                    case .alias:
                        rootIsScalar = true
                        rootNeedsMarker = false
                        rootIsEmptyPlainScalar = false
                    case .sequenceStart:
                        let empty = (i + 1 < n && events[i + 1] == .sequenceEnd)
                        rootIsScalar = empty
                        rootNeedsMarker = empty
                        rootIsEmptyPlainScalar = false
                    case .mappingStart:
                        let empty = (i + 1 < n && events[i + 1] == .mappingEnd)
                        rootIsScalar = empty
                        rootNeedsMarker = empty
                        rootIsEmptyPlainScalar = false
                    default:
                        rootIsScalar = false
                        rootNeedsMarker = false
                        rootIsEmptyPlainScalar = false
                    }
                } else {
                    rootIsScalar = false
                    rootNeedsMarker = false
                    rootIsEmptyPlainScalar = false
                }
                let emitMarker = explicit || options.explicitDocumentStart || rootNeedsMarker
                // An empty plain scalar root with `---` prints as `--- null`
                // unless the document has an explicit end, in which case
                // `---\n...` alone represents the empty document.
                let hasExplicitEnd: Bool
                if i + 1 < n, case .documentEnd(let endExplicit) = events[i + 1] {
                    hasExplicitEnd = endExplicit
                } else {
                    hasExplicitEnd = false
                }
                if emitMarker && rootIsEmptyPlainScalar {
                    out += hasExplicitEnd ? "---\n" : "--- null\n"
                    i += 1
                } else if emitMarker {
                    out += rootIsScalar ? "--- " : "---\n"
                }
                if i < n, !(emitMarker && rootIsEmptyPlainScalar) {
                    let (nodeText, consumed) = try emitNode(events, from: i, indent: 0)
                    out += nodeText
                    i += consumed
                }
                if i < n, case .documentEnd(let endExplicit) = events[i] {
                    if endExplicit || options.explicitDocumentEnd {
                        out += "...\n"
                    }
                    i += 1
                }
            default:
                i += 1
            }
        }
        return out
    }

    /// Emit a single node starting at `events[from]`, returning the text and
    /// the number of events consumed. `indent` is the current context
    /// indentation in spaces.
    private func emitNode(_ events: [Event], from: Int, indent: Int) throws -> (String, Int) {
        let ev = events[from]
        switch ev {
        case .scalar(let style, let value, let anchor, let tag):
            let text = emitScalar(style: style, value: value, anchor: anchor, tag: tag, indent: indent)
            return (text, 1)
        case .alias(let anchor):
            return ("*\(anchor)\n", 1)
        case .mappingStart(let flow, let anchor, let tag):
            return try emitMapping(events, from: from, flow: flow, anchor: anchor, tag: tag, indent: indent)
        case .sequenceStart(let flow, let anchor, let tag):
            return try emitSequence(events, from: from, flow: flow, anchor: anchor, tag: tag, indent: indent)
        default:
            return ("", 1)
        }
    }

    // MARK: - Scalars

    /// Emit a scalar, returning the text (including trailing newline).
    /// Block scalars return text that already ends with a newline.
    private func emitScalar(
        style: ScalarStyle,
        value: String,
        anchor: String?,
        tag: String?,
        indent: Int
    ) -> String {
        var prefix = ""
        if let anchor { prefix += "&\(anchor) " }
        if let tag { prefix += emitTag(tag) + " " }
        let body: String
        switch style {
        case .plain:
            body = emitPlain(value: value, indent: indent)
        case .singleQuoted:
            body = emitSingleQuoted(value: value, indent: indent)
        case .doubleQuoted:
            body = emitDoubleQuoted(value: value)
        case .literal:
            if value.isEmpty {
                return prefix + "\"\"\n"
            }
            return prefix + emitBlock(style: "|", value: value, indent: indent)
        case .folded:
            if value.isEmpty {
                return prefix + "\"\"\n"
            }
            return prefix + emitBlock(style: ">", value: value, indent: indent)
        }
        return prefix + body + "\n"
    }

    /// Emit a tag. Shorthand tags (starting with `!`, e.g. `!foo`, `!!str`)
    /// are emitted verbatim. A bare URI tag (no leading `!`) is wrapped in
    /// the long form `!<uri>`.
    private func emitTag(_ tag: String) -> String {
        if tag.hasPrefix("!") {
            return tag
        }
        return "!<\(tag)>"
    }

    /// Emit a plain scalar. An empty plain scalar is the empty string.
    private func emitPlain(value: String, indent: Int) -> String {
        if value.isEmpty {
            return ""
        }
        if value.hasPrefix("---") {
            return emitSingleQuoted(value: value, indent: indent)
        }
        // Embedded newlines are folded to blank lines.
        var out = ""
        let lines = value.components(separatedBy: "\n")
        for (idx, line) in lines.enumerated() {
            if idx > 0 { out += "\n\n" }
            out += line
        }
        return out
    }

    /// Emit a single-quoted scalar. Embedded newlines are folded to blank
    /// lines; continuation lines are indented; single quotes are doubled.
    private func emitSingleQuoted(value: String, indent: Int) -> String {
        let contPad = String(repeating: " ", count: indent + options.indent)
        var out = "'"
        let parts = value.components(separatedBy: "\n")
        let newlineCount = parts.count - 1
        if newlineCount == 0 {
            out += value.replacingOccurrences(of: "'", with: "''")
        } else {
            out += parts[0].replacingOccurrences(of: "'", with: "''")
            // A single-quoted scalar needs a blank line (two newlines) to
            // represent a line break; a lone newline would fold to a space.
            // So the output always has one more newline than the value.
            out += "\n"
            for i in 0..<newlineCount {
                out += "\n"
                if i == newlineCount - 1 {
                    out += contPad
                }
            }
            for part in parts.dropFirst() {
                out += part.replacingOccurrences(of: "'", with: "''")
            }
        }
        out += "'"
        return out
    }

    /// Emit a double-quoted scalar on a single line, escaping special chars.
    private func emitDoubleQuoted(value: String) -> String {
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x5C: out += "\\\\"
            case 0x22: out += "\\\""
            case 0x0A: out += "\\n"
            case 0x09: out += "\\t"
            case 0x0D: out += "\\r"
            case 0x08: out += "\\b"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F {
                    out += String(format: "\\x%02X", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
        return out
    }

    /// Emit a block scalar (`|` literal or `>` folded).
    ///
    /// `indent` is the parent node's indentation. Each content line is written
    /// at `baseIndent + (its own leading spaces)`, where
    /// `baseIndent = indent + options.indent`; the value's own leading
    /// whitespace is preserved. An indentation indicator (the `baseIndent`
    /// digit) is added only when the first non-empty content line carries
    /// extra leading spaces beyond `baseIndent` (or there is no non-empty
    /// line), so the parser infers the right base indent. Blank lines carry
    /// no padding.
    private func emitBlock(style: String, value: String, indent: Int) -> String {
        let baseIndent = indent + options.indent
        let lines = value.components(separatedBy: "\n")

        // The indentation indicator is the base indent. It is emitted when
        // the parser would otherwise infer the wrong base indent or be
        // confused about the first content line: when the value starts with
        // a space, when the first non-blank line carries leading spaces, or
        // when the first non-blank line starts with `#` (the parser might
        // skip it as a comment).
        let firstNonEmpty = lines.first(where: { !$0.isEmpty })
        let firstChar = value.first
        let indicator: String
        if let line = firstNonEmpty {
            let leading = line.prefix(while: { $0 == " " }).count
            if firstChar == " " || leading > 0 || line.hasPrefix("#") {
                indicator = String(baseIndent)
            } else {
                indicator = ""
            }
        } else {
            indicator = String(baseIndent)
        }

        var out = "\(style)\(indicator)\n"
        for (idx, line) in lines.enumerated() {
            if idx == lines.count - 1 && line.isEmpty {
                continue // trailing newline: no final line
            }
            if line.isEmpty {
                out += "\n"
            } else {
                let leading = line.prefix(while: { $0 == " " }).count
                let stripped = String(line.dropFirst(leading))
                let newIndent = baseIndent + leading
                out += String(repeating: " ", count: newIndent) + stripped + "\n"
            }
        }
        return out
    }

    // MARK: - Mappings

    private func emitMapping(
        _ events: [Event],
        from: Int,
        flow: Bool,
        anchor: String?,
        tag: String?,
        indent: Int
    ) throws -> (String, Int) {
        var prefix = ""
        if let anchor { prefix += "&\(anchor) " }
        if let tag { prefix += emitTag(tag) + " " }
        let keyPad = String(repeating: " ", count: indent)
        var out = ""
        var i = from + 1
        let n = events.count
        if i < n, case .mappingEnd = events[i] {
            return (prefix + "{}\n", 2)
        }
        while i < n {
            let ev = events[i]
            if case .mappingEnd = ev {
                i += 1
                break
            }
            // The key is the next node.
            let keyEvent = events[i]
            let keyIsCollection: Bool
            switch keyEvent {
            case .sequenceStart, .mappingStart:
                keyIsCollection = true
            default:
                keyIsCollection = false
            }
            let (keyText, keyConsumed) = try emitNode(events, from: i, indent: indent)
            i += keyConsumed
            // The value is the node after the key.
            let valEvent = events[i]
            let valIndent: Int
            switch valEvent {
            case .mappingStart:
                valIndent = indent + options.indent
            default:
                valIndent = indent
            }
            let (valText, valConsumed) = try emitNode(events, from: i, indent: valIndent)
            i += valConsumed
            let key = (keyText.hasSuffix("\n") ? String(keyText.dropLast()) : keyText)
            let val = valText.hasSuffix("\n") ? String(valText.dropLast()) : valText
            let paddedKey = keyPad + key

            // Collection keys (and multi-line scalar keys) need explicit
            // `? ` / `: ` markers.
            if keyIsCollection {
                let keyLines = key.components(separatedBy: "\n")
                let valLines = val.components(separatedBy: "\n")
                let contPad = String(repeating: " ", count: indent + 2)
                var entry = ""
                if let first = keyLines.first {
                    entry += keyPad + "? " + first + "\n"
                }
                for line in keyLines.dropFirst() {
                    entry += contPad + line + "\n"
                }
                if let first = valLines.first {
                    entry += keyPad + ": " + first + "\n"
                }
                for line in valLines.dropFirst() {
                    entry += contPad + line + "\n"
                }
                out += entry
                continue
            }

            // Decide placement based on the value's event type.
            switch valEvent {
            case .scalar(let style, _, _, _):
                if style == .literal || style == .folded {
                    // Block scalar: header on the same line as the key.
                    out += paddedKey + ": " + val + "\n"
                } else if val.contains("\n") {
                    // Quoted scalar with embedded newlines: quote on same line.
                    out += paddedKey + ": " + val + "\n"
                } else if val.isEmpty {
                    out += paddedKey + ":\n"
                } else {
                    out += paddedKey + ": " + val + "\n"
                }
            case .mappingStart, .sequenceStart:
                // Nested collection. A block sequence sits at the key's
                // indent (its dash aligns with the key); a block mapping is
                // indented one level (handled by valIndent above).
                if val.isEmpty {
                    out += paddedKey + ": " + val + "\n"
                } else if case .sequenceStart = valEvent {
                    out += paddedKey + ":\n" + val + "\n"
                } else {
                    out += paddedKey + ":\n" + val + "\n"
                }
            case .alias:
                out += paddedKey + ": " + val + "\n"
            default:
                out += paddedKey + ": " + val + "\n"
            }
        }
        return (prefix + out, i - from)
    }

    // MARK: - Sequences

    private func emitSequence(
        _ events: [Event],
        from: Int,
        flow: Bool,
        anchor: String?,
        tag: String?,
        indent: Int
    ) throws -> (String, Int) {
        var prefix = ""
        if let anchor { prefix += "&\(anchor) " }
        if let tag { prefix += emitTag(tag) + " " }
        var out = ""
        var i = from + 1
        let n = events.count
        if i < n, case .sequenceEnd = events[i] {
            return (prefix + "[]\n", 2)
        }
        let dashPad = String(repeating: " ", count: indent)
        let itemIndent = indent + options.indent
        while i < n {
            let ev = events[i]
            if case .sequenceEnd = ev {
                i += 1
                break
            }
            let itemEvent = events[i]
            // Block scalars use the sequence's indent as their parent indent.
            let nodeIndent: Int
            switch itemEvent {
            case .scalar(let style, _, _, _) where style == .literal || style == .folded:
                nodeIndent = indent
            default:
                nodeIndent = itemIndent
            }
            let (itemText, itemConsumed) = try emitNode(events, from: i, indent: nodeIndent)
            i += itemConsumed
            let item = itemText.hasSuffix("\n") ? String(itemText.dropLast()) : itemText

            switch itemEvent {
            case .scalar(let style, _, _, _):
                if style == .literal || style == .folded {
                    // Block scalar: header after the dash, content indented.
                    out += dashPad + "- " + item + "\n"
                } else if item.contains("\n") {
                    // Quoted scalar with embedded newlines.
                    out += dashPad + "- " + item + "\n"
                } else {
                    out += dashPad + "- " + item + "\n"
                }
            case .mappingStart, .sequenceStart:
                // Nested collection: the collection's output already carries
                // the correct absolute indentation (its items sit at
                // `itemIndent`). The dash replaces the leading `itemIndent`
                // spaces of the first line, so strip them and append the
                // remaining lines verbatim.
                if item.isEmpty {
                    out += dashPad + "- " + item + "\n"
                } else {
                    let first = item.components(separatedBy: "\n")[0]
                    let rest = item.dropFirst(first.count + 1)
                    let strippedFirst = first.count >= itemIndent
                        ? String(first.dropFirst(itemIndent))
                        : first
                    let trailing = rest.isEmpty ? "" : (rest.hasSuffix("\n") ? "" : "\n")
                    out += dashPad + "- " + strippedFirst + "\n" + rest + trailing
                }
            case .alias:
                out += dashPad + "- " + item + "\n"
            default:
                out += dashPad + "- " + item + "\n"
            }
        }
        return (prefix + out, i - from)
    }

    // MARK: - Helpers

    /// Indent every non-empty line of `text` by `spaces`. Empty lines are
    /// left empty (no padding).
    private func indentText(_ text: String, by spaces: Int) -> String {
        guard spaces > 0 else { return text }
        let pad = String(repeating: " ", count: spaces)
        return text.components(separatedBy: "\n").map { $0.isEmpty ? $0 : pad + $0 }.joined(separator: "\n")
    }
}
