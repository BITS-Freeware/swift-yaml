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
    /// Canonical (dumper) mode: re-derive scalar style from content and drop
    /// the `---` marker when the root is a scalar. See `docs/decisions/0005`.
    public var canonical: Bool

    public init(
        explicitDocumentStart: Bool = false,
        explicitDocumentEnd: Bool = false,
        indent: Int = 2,
        lineWidth: Int? = nil,
        canonical: Bool = false
    ) {
        self.explicitDocumentStart = explicitDocumentStart
        self.explicitDocumentEnd = explicitDocumentEnd
        self.indent = indent
        self.lineWidth = lineWidth
        self.canonical = canonical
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
                let rootIsRestyledBlock: Bool
                if i < n {
                    switch events[i] {
                    case .scalar(let style, let val, _, _):
                        rootIsScalar = true
                        rootNeedsMarker = false
                        rootIsEmptyPlainScalar = (style == .plain && val.isEmpty)
                        // In canonical mode, a block-scalar root that gets
                        // restyled to quoted drops the `---` marker (6FWR,
                        // T26H, T5N4).
                        if options.canonical && (style == .literal || style == .folded) {
                            let restyled = canonicalScalarStyle(eventStyle: style, value: val, isRoot: explicit)
                            rootIsRestyledBlock = (restyled == .singleQuoted || restyled == .doubleQuoted)
                        } else {
                            rootIsRestyledBlock = false
                        }
                    case .alias:
                        rootIsScalar = true
                        rootNeedsMarker = false
                        rootIsEmptyPlainScalar = false
                        rootIsRestyledBlock = false
                    case .sequenceStart:
                        let empty = (i + 1 < n && events[i + 1] == .sequenceEnd)
                        rootIsScalar = empty
                        rootNeedsMarker = empty
                        rootIsEmptyPlainScalar = false
                        rootIsRestyledBlock = false
                    case .mappingStart:
                        let empty = (i + 1 < n && events[i + 1] == .mappingEnd)
                        rootIsScalar = empty
                        rootNeedsMarker = empty
                        rootIsEmptyPlainScalar = false
                        rootIsRestyledBlock = false
                    default:
                        rootIsScalar = false
                        rootNeedsMarker = false
                        rootIsEmptyPlainScalar = false
                        rootIsRestyledBlock = false
                    }
                } else {
                    rootIsScalar = false
                    rootNeedsMarker = false
                    rootIsEmptyPlainScalar = false
                    rootIsRestyledBlock = false
                }
                let emitMarker: Bool
                // Both canonical and non-canonical modes use the same marker
                // rule: emit `---` when the document start is explicit in the
                // event stream, when the option forces it, or when the root
                // is an empty plain scalar (which needs a marker to be
                // representable). The marker text is `--- ` for scalar roots
                // (so the value follows on the same line) and `---\n` for
                // collection roots. In canonical mode a block-scalar root
                // that gets restyled to quoted drops the marker (6FWR, T26H).
                emitMarker = (explicit || options.explicitDocumentStart || rootNeedsMarker) && !rootIsRestyledBlock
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
                } else if i < n {
                    let (prefix, nodeText, consumed) = try emitNode(events, from: i, indent: 0, isRoot: explicit)
                    if emitMarker && rootIsScalar {
                        out += "--- "
                    } else if emitMarker {
                        // Collection root with a marker: the anchor/tag
                        // prefix, if any, goes on the `---` line.
                        out += prefix.isEmpty ? "---\n" : "--- " + prefix + "\n"
                    } else if !rootIsScalar && !prefix.isEmpty {
                        // Collection root without a marker but with an
                        // anchor or tag: the prefix goes on its own line.
                        out += prefix + "\n"
                    }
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
    private func emitNode(_ events: [Event], from: Int, indent: Int, isRoot: Bool = false) throws -> (String, String, Int) {
        let ev = events[from]
        switch ev {
        case .scalar(let style, let value, let anchor, let tag):
            let effectiveStyle = options.canonical ? canonicalScalarStyle(eventStyle: style, value: value, isRoot: isRoot) : style
            let text = emitScalar(style: effectiveStyle, value: value, anchor: anchor, tag: tag, indent: indent)
            return ("", text, 1)
        case .alias(let anchor):
            return ("", "*\(anchor)\n", 1)
        case .mappingStart(let flow, let anchor, let tag):
            return try emitMapping(events, from: from, flow: flow, anchor: anchor, tag: tag, indent: indent)
        case .sequenceStart(let flow, let anchor, let tag):
            return try emitSequence(events, from: from, flow: flow, anchor: anchor, tag: tag, indent: indent)
        default:
            return ("", "", 1)
        }
    }

    /// In canonical mode, re-derive the scalar style from content.
    /// The event's style determines the type: `.plain` means the value is
    /// whatever it resolves to (int, float, bool, null, or string);
    /// `.singleQuoted`/`.doubleQuoted`/`.literal`/`.folded` mean it's a string.
    /// Quoted and block styles are preserved; plain styles are re-derived
    /// (a plain string that is plain-safe stays plain, otherwise it is
    /// double-quoted).
    private func canonicalScalarStyle(eventStyle: ScalarStyle, value: String, isRoot: Bool = false) -> ScalarStyle {
        // Preserve quoted styles.
        if eventStyle == .singleQuoted || eventStyle == .doubleQuoted {
            return eventStyle
        }
        // Block styles: convert to double-quoted if the value cannot
        // round-trip as a block scalar. A line that is only spaces
        // (but not empty) cannot be represented: the block emitter
        // strips trailing spaces, so the value would change.
        if eventStyle == .literal || eventStyle == .folded {
            let lines = value
                .split(separator: "\n", omittingEmptySubsequences: false)
            // A line that is only spaces (but not empty) cannot be
            // represented: the block emitter strips trailing spaces, so
            // the value would change.
            let hasSpaceOnlyLine = lines.contains { line in
                !line.isEmpty && line.allSatisfy { $0 == " " }
            }
            // A folded scalar whose line starts with a tab would fold
            // the tab into the preceding line's content, changing the
            // value (MJS9, R4YG). A literal scalar with a space
            // immediately before a tab cannot be re-indented without
            // shifting the tab (4ZYM). A root literal whose line starts
            // with a tab must be double-quoted (T5N4); nested literals
            // keep block style (J3BT, 96NN/00, Y79Y/001).
            let hasTabIssue: Bool
            if eventStyle == .folded {
                hasTabIssue = lines.contains { $0.first == "\t" }
            } else {
                hasTabIssue = lines.contains { $0.contains(" \t") }
                    || (isRoot && lines.contains { $0.first == "\t" })
            }
            if hasSpaceOnlyLine || hasTabIssue { return .doubleQuoted }
            return eventStyle
        }
        // Empty value: plain.
        if value.isEmpty {
            return .plain
        }
        // Plain event: check if it resolves to a non-string type.
        let resolved = Resolver.resolve(value, schema: .core)
        let isString = (resolved == .string(value))
        // Multi-line values: use single-quoted if no tabs, double-quoted if tabs.
        if value.contains("\n") {
            return value.contains("\t") ? .doubleQuoted : .singleQuoted
        }
        // Single-line: check if plain-safe.
        if isPlainSafe(value, isString: isString) {
            // Canonical form double-quotes values with non-ASCII (H3Z8).
            let hasNonASCII = value.unicodeScalars.contains { $0.value > 0x7E }
            if hasNonASCII { return .doubleQuoted }
            return .plain
        }
        // Not plain-safe: prefer single-quoted (the minimal quoting style).
        // Double-quoted is only needed when the value has non-ASCII
        // characters that must be escaped as \uXXXX (8CWC).
        let hasNonASCII = value.unicodeScalars.contains { $0.value > 0x7E }
        if hasNonASCII { return .doubleQuoted }
        return .singleQuoted
    }

    /// Whether a single-line value can be emitted as a plain scalar in
    /// block context. `isString` is true if the value is a string; in that
    /// case, plain emission is only safe if the value would NOT resolve to
    /// a different type (which would change the meaning).
    private func isPlainSafe(_ value: String, isString: Bool) -> Bool {
        // Empty is plain-safe (emitted as empty string).
        if value.isEmpty { return true }
        // Must not start with a space.
        if value.hasPrefix(" ") { return false }
        // Must not end with a space.
        if value.hasSuffix(" ") { return false }
        // Must not end with a colon: in block context a trailing `:` is the
        // mapping indicator, so `key::` + `: value` is ambiguous (8CWC).
        if value.hasSuffix(":") { return false }
        // Must not contain `: ` or ` #` (colon+space or space+hash).
        if value.contains(": ") || value.contains(" #") { return false }
        // Indicator characters. In block context, `-`, `?`, `:` are only
        // special when followed by a space (or at the end of the scalar).
        // All other indicators are always special at the start.
        let first = value.first!
        let conditional: Set<Character> = ["-", "?", ":"]
        let always: Set<Character> = [",", "[", "]", "{", "}", "#", "&", "*", "!", "|", ">", "'", "\"", "%", "@", "`"]
        if always.contains(first) { return false }
        if conditional.contains(first) {
            if value.count == 1 { return false }
            if value[value.index(after: value.startIndex)] == " " { return false }
        }
        // If the value is a string, it must not resolve to a different type.
        if isString {
            let resolved = Resolver.resolve(value, schema: .core)
            if resolved != .string(value) {
                return false
            }
        }
        return true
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
        // An empty body (empty plain scalar) drops the prefix's trailing
        // space so `&anchor` is not followed by a stray space.
        if body.isEmpty {
            let trimmed = prefix.hasSuffix(" ") ? String(prefix.dropLast()) : prefix
            return trimmed + "\n"
        }
        return prefix + body + "\n"
    }

    /// Emit a tag. Standard YAML 1.2 tags are emitted in shorthand form
    /// (`!!str`, `!!int`, etc.). Non-standard tags starting with `!` are
    /// emitted verbatim. A bare URI tag (no leading `!`) is wrapped in
    /// the long form `!<uri>`.
    private func emitTag(_ tag: String) -> String {
        if tag.hasPrefix("!") {
            return tag
        }
        // Convert standard YAML 1.2 tags to shorthand.
        let standardTags: [(String, String)] = [
            ("tag:yaml.org,2002:str", "!!str"),
            ("tag:yaml.org,2002:int", "!!int"),
            ("tag:yaml.org,2002:float", "!!float"),
            ("tag:yaml.org,2002:bool", "!!bool"),
            ("tag:yaml.org,2002:null", "!!null"),
            ("tag:yaml.org,2002:map", "!!map"),
            ("tag:yaml.org,2002:seq", "!!seq"),
            ("tag:yaml.org,2002:set", "!!set"),
            ("tag:yaml.org,2002:timestamp", "!!timestamp"),
            ("tag:yaml.org,2002:value", "!!value"),
            ("tag:yaml.org,2002:binary", "!!binary"),
            ("tag:yaml.org,2002:omap", "!!omap"),
            ("tag:yaml.org,2002:pairs", "!!pairs"),
        ]
        for (uri, shorthand) in standardTags where tag == uri {
            return shorthand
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
        if parts.count == 1 {
            out += value.replacingOccurrences(of: "'", with: "''")
        } else {
            out += parts[0].replacingOccurrences(of: "'", with: "''")
            // A single source newline folds to a space; a run of K source
            // newlines (K >= 2) folds to K-1 value newlines. So to emit V
            // value newlines, write V+1 source newlines. The continuation
            // part must be indented (contPad) on its own line.
            var pending = 0
            for part in parts.dropFirst() {
                if part.isEmpty {
                    pending += 1
                } else {
                    let srcNewlines = pending + 2
                    for _ in 0..<srcNewlines {
                        out += "\n"
                    }
                    out += contPad
                    out += part.replacingOccurrences(of: "'", with: "''")
                    pending = 0
                }
            }
            // Trailing newlines in the value. The continuation indent must
            // be present after the last newline so the parser can
            // distinguish the closing quote from content.
            if pending > 0 {
                let srcNewlines = pending + 1
                for _ in 0..<srcNewlines {
                    out += "\n"
                }
                out += contPad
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
                } else if options.canonical && scalar.value > 0x7E {
                    // Canonical form escapes non-ASCII as \uXXXX (G4RS, H3Z8);
                    // code points above the BMP need the 8-digit \U form.
                    if scalar.value > 0xFFFF {
                        out += String(format: "\\U%08X", scalar.value)
                    } else {
                        out += String(format: "\\u%04X", scalar.value)
                    }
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
    ///
    /// For folded scalars (`>`), the value's newlines are un-folded: a single
    /// newline between non-blank lines becomes a blank line in the block (so
    /// that re-folding produces the original newline). Consecutive newlines
    /// become that many blank lines.
    private func emitBlock(style: String, value: String, indent: Int) -> String {
        let baseIndent = indent + options.indent
        let lines = value.components(separatedBy: "\n")

        // Chomping indicator derived from the value's trailing newlines in
        // all modes: zero → strip, one → clip, two or more → keep. A value
        // that is entirely newlines (or empty) uses keep because clip and
        // keep produce the same value and the oracles prefer the explicit
        // form. (Clip always preserves exactly one trailing newline, so it
        // would corrupt a value that has none or more than one.)
        let chomp: String
        if style == "|" || style == ">" {
            var trailing = 0
            for ch in value.reversed() {
                if ch != "\n" { break }
                trailing += 1
            }
            let allNewlines = trailing == value.count
            chomp = allNewlines ? "+" : (trailing == 0 ? "-" : (trailing >= 2 ? "+" : ""))
        } else {
            chomp = ""
        }

        // For folded scalars, un-fold the value: a single newline between
        // non-blank lines becomes a blank line; consecutive newlines become
        // that many blank lines.
        let blockLines: [String]
        if style == ">" {
            blockLines = unfoldForBlock(lines)
        } else {
            blockLines = lines
        }

        // The indentation indicator is the content's indent *relative* to
        // the parent node, which is `options.indent` (the parser adds it to
        // the parent's indent to get the absolute content column). It is
        // emitted for folded scalars whenever nested, and for literal
        // scalars when the value is empty or whitespace-only, or when the
        // first non-blank line carries leading spaces. In non-canonical mode
        // it is also emitted when the value starts with a space, or when the
        // first non-blank line starts with `#` (the parser might otherwise
        // skip it as a comment).
        let firstNonEmpty = blockLines.first(where: { !$0.isEmpty })
        let firstChar = value.first
        let indicator: String
        if options.canonical {
            if let line = firstNonEmpty {
                let leading = line.prefix(while: { $0 == " " }).count
                // A first non-empty line that starts with `#` would be
                // parsed as a comment unless the indent indicator forces
                // it to be content (R4YG).
                indicator = (leading > 0 || line.hasPrefix("#")) ? String(options.indent) : ""
            } else {
                indicator = String(options.indent)
            }
        } else if let line = firstNonEmpty {
            let leading = line.prefix(while: { $0 == " " }).count
            if firstChar == " " || leading > 0 || line.hasPrefix("#") {
                indicator = String(options.indent)
            } else {
                indicator = ""
            }
        } else {
            indicator = String(options.indent)
        }

        var out = "\(style)\(indicator)\(chomp)\n"
        for (idx, line) in blockLines.enumerated() {
            if idx == blockLines.count - 1 && line.isEmpty {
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

    /// Un-fold a value's lines for emission in a folded block scalar.
    /// A single newline between non-blank lines becomes a blank line.
    /// Consecutive newlines become that many blank lines.
    private func unfoldForBlock(_ lines: [String]) -> [String] {
        var result: [String] = []
        var i = 0
        while i < lines.count {
            result.append(lines[i])
            i += 1
            // Count consecutive empty lines.
            var emptyCount = 0
            while i < lines.count && lines[i].isEmpty {
                emptyCount += 1
                i += 1
            }
            // A single newline between two non-blank, base-indented lines
            // folds to a space, so an extra blank line is needed to
            // preserve the break (4Q9F, TS54). This only applies when both
            // adjacent lines are at the base indent (no leading spaces);
            // if either line is more-indented, the break is already
            // preserved by the indentation (6VJK, 7T8X). The trailing
            // empty line is an artifact of splitting on \n and gets no
            // extra blank.
            let isTrailing = (i == lines.count)
            let blanks: Int
            if !isTrailing {
                let prevLine = result.last ?? ""
                let nextLine = lines[i]
                let prevNonEmpty = !prevLine.isEmpty
                let prevAtBase = !prevLine.hasPrefix(" ")
                let nextAtBase = !nextLine.hasPrefix(" ")
                blanks = (prevNonEmpty && prevAtBase && nextAtBase)
                    ? emptyCount + 1 : emptyCount
            } else {
                blanks = emptyCount
            }
            for _ in 0..<blanks {
                result.append("")
            }
        }
        return result
    }

    // MARK: - Mappings

    private func emitMapping(
        _ events: [Event],
        from: Int,
        flow: Bool,
        anchor: String?,
        tag: String?,
        indent: Int
    ) throws -> (String, String, Int) {
        var prefix = ""
        if let anchor { prefix += "&\(anchor) " }
        if let tag { prefix += emitTag(tag) + " " }
        prefix = prefix.hasSuffix(" ") ? String(prefix.dropLast()) : prefix
        let keyPad = String(repeating: " ", count: indent)
        var out = ""
        var i = from + 1
        let n = events.count
        if i < n, case .mappingEnd = events[i] {
            return (prefix, "{}\n", 2)
        }
        while i < n {
            let ev = events[i]
            if case .mappingEnd = ev {
                i += 1
                break
            }
            // The key is the next node.
            let keyEvent = events[i]
            let keyNeedsExplicit: Bool
            switch keyEvent {
            case .sequenceStart, .mappingStart:
                keyNeedsExplicit = true
            case .scalar(_, let keyVal, _, _):
                keyNeedsExplicit = keyVal.contains("\n")
            default:
                keyNeedsExplicit = false
            }
            let keyIsPlainScalar: Bool
            if case .scalar(let style, _, _, _) = keyEvent {
                keyIsPlainScalar = (style == .plain)
            } else {
                keyIsPlainScalar = false
            }
            let (keyPrefix, keyText, keyConsumed) = try emitNode(events, from: i, indent: indent)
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
            let (valPrefix, valText, valConsumed) = try emitNode(events, from: i, indent: valIndent)
            i += valConsumed
            let key = (keyText.hasSuffix("\n") ? String(keyText.dropLast()) : keyText)
            let val = valText.hasSuffix("\n") ? String(valText.dropLast()) : valText
            let paddedKey = keyPad + key

            // Collection keys (and multi-line scalar keys) need explicit
            // `? ` / `: ` markers. The key and value texts already carry
            // their own leading spaces (emitted at `indent` and `valIndent`
            // respectively), so strip those from the first line before
            // placing it after `? ` / `: `; collection continuation lines
            // are re-padded to `indent + 2`, while block-scalar continuation
            // lines already sit at the right indent and are kept verbatim.
            // An empty flow collection key (`[]` or `{}`) is self-delimiting
            // on one line and does not need the `? ` wrapper (`[]: x`).
            if keyNeedsExplicit && key != "[]" && key != "{}" {
                let keyLines = key.components(separatedBy: "\n")
                let contPad = String(repeating: " ", count: indent + 2)
                func deindent(_ s: String, _ n: Int) -> String {
                    var i = 0
                    while i < n && i < s.count && s[s.index(s.startIndex, offsetBy: i)] == " " { i += 1 }
                    return String(s.dropFirst(i))
                }
                let keyIsBlockScalar: Bool
                if case .scalar(let style, _, _, _) = keyEvent {
                    keyIsBlockScalar = (style == .literal || style == .folded)
                } else { keyIsBlockScalar = false }
                let valIsBlockScalar: Bool
                if case .scalar(let style, _, _, _) = valEvent {
                    valIsBlockScalar = (style == .literal || style == .folded)
                } else { valIsBlockScalar = false }
                let valIsBlockSequence: Bool
                if case .sequenceStart = valEvent {
                    valIsBlockSequence = true
                } else { valIsBlockSequence = false }
                var entry = ""
                if !keyPrefix.isEmpty {
                    // A collection key with an anchor/tag: the prefix goes on
                    // the `?` line, the key body verbatim (its lines already
                    // sit at `indent + 2`).
                    entry += keyPad + "? " + keyPrefix + "\n"
                    entry += keyText
                } else {
                    if let first = keyLines.first {
                        entry += keyPad + "? " + deindent(first, indent) + "\n"
                    }
                    for line in keyLines.dropFirst() {
                        if keyIsBlockScalar {
                            entry += line + "\n"
                        } else {
                            entry += contPad + deindent(line, indent) + "\n"
                        }
                    }
                }
                // The value: first line after `: `, the rest re-padded. An
                // empty value gets a bare `:` with no trailing space.
                let valLines = val.components(separatedBy: "\n")
                let valFirst = valLines.first.map { deindent($0, valIndent) } ?? ""
                if valPrefix.isEmpty && valFirst.isEmpty {
                    entry += keyPad + ":\n"
                } else if val.hasPrefix("[") || val.hasPrefix("{") {
                    // Flow collection: single-line, inline after the prefix.
                    let body = val.trimmingCharacters(in: .newlines)
                    entry += keyPad + ": " + (valPrefix.isEmpty ? "" : valPrefix + " ") + body + "\n"
                } else if !valPrefix.isEmpty && val.contains("\n") {
                    // Multi-line collection value with a tag/anchor prefix:
                    // the prefix goes on the `:` line alone; the collection
                    // body is re-indented to `contPad` on subsequent lines.
                    // Block scalars are kept verbatim (their lines already
                    // sit at the right columns). Block sequences are
                    // re-indented so their dashes align with the key.
                    entry += keyPad + ": " + valPrefix + "\n"
                    for line in valLines {
                        if valIsBlockScalar {
                            entry += line + "\n"
                        } else if valIsBlockSequence {
                            entry += keyPad + line + "\n"
                        } else {
                            entry += contPad + deindent(line, valIndent) + "\n"
                        }
                    }
                } else if valIsBlockSequence {
                    // A block sequence value: the first dash merges into the
                    // `: ` line (no prefix), or the prefix goes on the `: `
                    // line alone and the sequence body starts on the next
                    // line (with a prefix). Continuation lines are re-padded
                    // to `contPad` so their dashes align.
                    if valPrefix.isEmpty {
                        entry += keyPad + ": " + valFirst + "\n"
                        for line in valLines.dropFirst() {
                            entry += contPad + deindent(line, valIndent) + "\n"
                        }
                    } else {
                        entry += keyPad + ": " + valPrefix + "\n"
                        for line in valLines {
                            entry += contPad + deindent(line, valIndent) + "\n"
                        }
                    }
                } else {
                    entry += keyPad + ": " + (valPrefix.isEmpty ? "" : valPrefix + " ") + valFirst + "\n"
                    for line in valLines.dropFirst() {
                        if valIsBlockScalar {
                            entry += line + "\n"
                        } else {
                            entry += contPad + deindent(line, valIndent) + "\n"
                        }
                    }
                }
                out += entry
                continue
            }

            // Decide placement based on the value's event type. A key
            // that is just an anchor or tag (no value) gets a space
            // before the colon (`&a : b`, `!!str : b`). An alias key
            // always gets a space (`*a : b`). A key with a value after
            // the anchor/tag does not (`&a a: b`).
            let keyIsBareAnchorOrTag: Bool
            if case .scalar(_, let keyVal, let keyAnchor, let keyTag) = keyEvent {
                keyIsBareAnchorOrTag = keyVal.isEmpty && (keyAnchor != nil || keyTag != nil)
            } else {
                keyIsBareAnchorOrTag = false
            }
            let keyIsAlias: Bool
            if case .alias = keyEvent { keyIsAlias = true } else { keyIsAlias = false }
            let keyHasPrefix = keyIsBareAnchorOrTag || keyIsAlias
            let colon = keyHasPrefix ? " : " : ": "
            switch valEvent {
            case .scalar(let style, _, _, _):
                if style == .literal || style == .folded {
                    // Block scalar: header on the same line as the key.
                    out += paddedKey + colon + val + "\n"
                } else if val.contains("\n") {
                    // Quoted scalar with embedded newlines: quote on same line.
                    out += paddedKey + colon + val + "\n"
                } else if val.isEmpty {
                    // In canonical mode, an empty plain scalar value in a
                    // root flow mapping with a plain non-empty key is
                    // rendered as `null` (4ABK). Quoted keys (C2DT) and
                    // empty keys (DFF7) keep the empty value, as do block
                    // mappings (7W2P, 2XXW, 8KB6).
                    if options.canonical && flow && style == .plain && indent == 0
                        && keyIsPlainScalar && !key.isEmpty {
                        out += paddedKey + colon + "null\n"
                    } else {
                        out += paddedKey + (keyHasPrefix ? " :" : ":") + "\n"
                    }
                } else {
                    out += paddedKey + colon + val + "\n"
                }
            case .mappingStart, .sequenceStart:
                // Empty flow collections stay inline: `key: {}`.
                if val == "{}" || val == "[]" {
                    out += paddedKey + ": " + (valPrefix.isEmpty ? "" : valPrefix + " ") + val + "\n"
                } else if val.hasPrefix("{") || val.hasPrefix("[") {
                    // Flow collections are single-line: keep them inline
                    // after the prefix (a prefix on its own line would
                    // strand the tag and break the parse).
                    out += paddedKey + colon + (valPrefix.isEmpty ? "" : valPrefix + " ") + val + "\n"
                } else {
                    // Nested collection. A block sequence sits at the key's
                    // indent (its dash aligns with the key); a block mapping is
                    // indented one level (handled by valIndent above). The
                    // collection's anchor/tag prefix, if any, goes on the key
                    // line after the colon.
                    let keyLine = paddedKey + (keyHasPrefix ? " :" : ":") + (valPrefix.isEmpty ? "" : " " + valPrefix) + "\n"
                    out += keyLine + val + "\n"
                }
            case .alias:
                out += paddedKey + colon + val + "\n"
            default:
                out += paddedKey + colon + val + "\n"
            }
        }
        return (prefix, out, i - from)
    }

    // MARK: - Sequences

    private func emitSequence(
        _ events: [Event],
        from: Int,
        flow: Bool,
        anchor: String?,
        tag: String?,
        indent: Int
    ) throws -> (String, String, Int) {
        var prefix = ""
        if let anchor { prefix += "&\(anchor) " }
        if let tag { prefix += emitTag(tag) + " " }
        prefix = prefix.hasSuffix(" ") ? String(prefix.dropLast()) : prefix
        var out = ""
        var i = from + 1
        let n = events.count
        if i < n, case .sequenceEnd = events[i] {
            return (prefix, "[]\n", 2)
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
            let (itemPrefix, itemText, itemConsumed) = try emitNode(events, from: i, indent: nodeIndent)
            i += itemConsumed
            let item = itemText.hasSuffix("\n") ? String(itemText.dropLast()) : itemText

            switch itemEvent {
            case .scalar(let style, _, _, _):
                if style == .literal || style == .folded {
                    // Block scalar: header after the dash, content indented.
                    out += dashPad + "- " + itemPrefix + item + "\n"
                } else if item.contains("\n") {
                    // Quoted scalar with embedded newlines.
                    out += dashPad + "- " + itemPrefix + item + "\n"
                } else if itemPrefix.isEmpty && item.isEmpty {
                    // Empty entry: bare dash, no trailing space.
                    out += dashPad + "-\n"
                } else {
                    out += dashPad + "- " + itemPrefix + item + "\n"
                }
            case .mappingStart, .sequenceStart:
                // Nested collection. If it carries an anchor/tag prefix,
                // the prefix goes on the dash line and the collection is
                // emitted verbatim (its items already sit at `itemIndent`).
                // Otherwise the dash replaces the leading `itemIndent`
                // spaces of the first line.
                if !itemPrefix.isEmpty {
                    if item == "{}" || item == "[]"
                        || item.hasPrefix("{") || item.hasPrefix("[") {
                        // Empty or flow collections are single-line: keep
                        // them inline after the prefix.
                        out += dashPad + "- " + itemPrefix + " " + item + "\n"
                    } else {
                        out += dashPad + "- " + itemPrefix + "\n" + itemText
                    }
                } else {
                    // Empty or flow collections are single-line: keep them
                    // inline after the dash.
                    if item == "{}" || item == "[]"
                        || item.hasPrefix("{") || item.hasPrefix("[") {
                        out += dashPad + "- " + item + "\n"
                    } else {
                        let first = item.components(separatedBy: "\n")[0]
                        // The nested collection's lines carry `itemIndent`
                        // leading spaces (its own `dashPad`/`keyPad`). Strip
                        // those to see what the first line actually is.
                        let strippedFirst = first.count >= itemIndent
                            ? String(first.dropFirst(itemIndent))
                            : first
                        // The "dash replaces leading spaces" optimization
                        // works for both nested block mappings and nested
                        // block sequences: the nested collection's lines
                        // carry `itemIndent` leading spaces, and shifting
                        // every line by `delta = 2 - options.indent` keeps
                        // them aligned with the merged dash.
                        let delta = 2 - options.indent
                        let rest = item.dropFirst(first.count + 1)
                        let trailing = rest.isEmpty ? "" : (rest.hasSuffix("\n") ? "" : "\n")
                        func shiftLine(_ line: String) -> String {
                            guard delta != 0 else { return line }
                            // An empty line has no leading spaces to shift;
                            // shifting it would fabricate a phantom space
                            // that misaligns the following item.
                            if line.isEmpty { return "" }
                            let lead = line.prefix(while: { $0 == " " }).count
                            let newLead = max(0, lead + delta)
                            return String(repeating: " ", count: newLead)
                                + line.dropFirst(lead)
                        }
                        let restLines = rest.components(separatedBy: "\n")
                        var newRest = ""
                        for (idx, line) in restLines.enumerated() {
                            newRest += shiftLine(line)
                            if idx < restLines.count - 1 { newRest += "\n" }
                        }
                        out += dashPad + "- " + strippedFirst + "\n" + newRest + trailing
                    }
                }
            case .alias:
                out += dashPad + "- " + item + "\n"
            default:
                out += dashPad + "- " + item + "\n"
            }
        }
        return (prefix, out, i - from)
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
