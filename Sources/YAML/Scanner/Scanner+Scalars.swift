import Foundation

/// Scalar, anchor and tag token fetching for the scanner.
extension Scanner {

    enum AnchorKind { case alias, anchor }

    /// Fetch a plain (unquoted) scalar.
    ///
    /// A plain scalar may span multiple lines. Line breaks are folded: a
    /// single break becomes a space, and a run of N breaks becomes N−1
    /// newlines (a space when N=1). The scalar ends at a `#` comment, at a
    /// `: ` value indicator, at a flow indicator (in flow context), or when
    /// the next content line is not indented past the current block indent.
    func fetchPlainScalar() throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        lastPlainScalarWasMultiLine = false
        // The minimum column for a continuation line. In block context this
        // is one past the current block indent; in flow context there is no
        // indentation requirement.
        let minCol = flowLevel > 0 ? 0 : indent + 1
        var chunks: [String] = []
        var hadMultiLineFold = false
        var scalarEndedOnLine = 0
        var endOffset = startOffset
        while true {
            guard let c = reader.peek() else { break }
            // A `#` at the start of a content run ends the scalar.
            if c == "#" {
                break
            }
            // Scan a run of plain-scalar characters.
            var length = 0
            while true {
                guard let ch = reader.peek(length) else { break }
                if ch == "\0" || ch == " " || ch == "\t"
                    || ch == "\r" || ch == "\n" {
                    break
                }
                if ch == ":" {
                    if let n = reader.peek(length + 1),
                       reader.isBlankOrBreak(n) {
                        break
                    }
                    if flowLevel > 0, let n = reader.peek(length + 1),
                       ",[]{}".contains(n) {
                        break
                    }
                }
                if flowLevel > 0 && (ch == "," || ch == "[" || ch == "]" || ch == "{" || ch == "}") {
                    break
                }
                length += 1
            }
            if length == 0 {
                break
            }
            // Consume the run.
            var run = ""
            for _ in 0..<length {
                run.append(reader.advance()!)
            }
            chunks.append(run)
            endOffset = reader.byteOffset
            scalarEndedOnLine = reader.line
            // Scan trailing spaces and line breaks (folding).
            let (folded, crossedLine) = scanPlainSpaces(minCol: minCol)
            // Stop if there are no more spaces/breaks, a comment follows,
            // or (in block context) the next line is not indented enough.
            // The folded breaks are only part of the scalar when it
            // continues to another content run, so append them after these
            // checks — trailing breaks at the end of the scalar are dropped.
            if folded.isEmpty {
                break
            }
            if let c = reader.peek(), c == "#" {
                break
            }
            if flowLevel == 0 && (reader.column - 1) < minCol {
                break
            }
            chunks.append(contentsOf: folded)
            hadMultiLineFold = hadMultiLineFold || crossedLine
        }
        var value = chunks.joined()
        // Trim trailing blanks (they are not part of the scalar).
        while value.hasSuffix(" ") || value.hasSuffix("\t") {
            value.removeLast()
        }
        if value.isEmpty {
            throw scannerError("unexpected end of plain scalar",
                                line: startLine, column: startCol, offset: startOffset)
        }
        lastPlainScalarWasMultiLine = hadMultiLineFold && scalarEndedOnLine == reader.line
        if hadMultiLineFold && flowLevel == 0 {
            try? removePossibleSimpleKey()
        }
        tokens.append(.scalar(value: value, style: .plain))
        appendContentMark(start: startOffset, end: endOffset)
    }

    /// Consume trailing spaces and line breaks after a plain-scalar content
    /// run, returning the folded chunks. A single break folds to a space;
    /// a run of N breaks yields N−1 newlines (a space when N=1). Stops at a
    /// document indicator (`---`/`...`).
    /// The boolean reports whether the fold crossed a line boundary.
    private func scanPlainSpaces(minCol: Int) -> ([String], Bool) {
        var chunks: [String] = []
        // Consume a run of indentation whitespace (spaces and tabs). A tab in
        // the indentation region is foldable whitespace, not content.
        var spaces = ""
        while let c = reader.peek(), c == " " || c == "\t" {
            spaces.append(reader.advance()!)
        }
        guard let ch = reader.peek(), reader.isBreak(ch) else {
            return ([spaces].filter { !$0.isEmpty }, false)
        }
        // Consume the first line break.
        let firstBreak = reader.advance()!
        // A new line starts a new simple key (PyYAML: allow_simple_key = True).
        simpleKeysAllowed = true
        // Check for a document indicator.
        if isDocumentIndicatorAhead() {
            return ([], false)
        }
        // Consume additional indentation whitespace and line breaks.
        var breaks: [Character] = []
        while let c = reader.peek() {
            if c == " " || c == "\t" {
                reader.advance()
            } else if reader.isBreak(c) {
                breaks.append(reader.advance()!)
                if isDocumentIndicatorAhead() {
                    return ([], false)
                }
            } else {
                break
            }
        }
        // Fold: a single break → space; N breaks → N−1 newlines.
        if firstBreak != "\n" {
            chunks.append(String(firstBreak))
        } else if breaks.isEmpty {
            chunks.append(" ")
        }
        chunks.append(contentsOf: breaks.map { String($0) })
        return (chunks, true)
    }

    /// Whether the next three characters form a document indicator
    /// (`---` or `...`) followed by a blank, break, or end of input.
    private func isDocumentIndicatorAhead() -> Bool {
        guard let a = reader.peek(0), let b = reader.peek(1), let c = reader.peek(2) else {
            return false
        }
        let isIndicator = (a == "-" && b == "-" && c == "-")
            || (a == "." && b == "." && c == ".")
        guard isIndicator else { return false }
        if let d = reader.peek(3) {
            return reader.isBlankOrBreak(d)
        }
        return true
    }

    /// Fetch a single- or double-quoted flow scalar.
    func fetchFlowScalar(_ style: ScalarStyle) throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        let quote = style == .singleQuoted ? Character("'") : Character("\"")
        reader.advance() // consume opening quote
        var value = ""
        // Once a blank line is seen in this scalar, tabs at line start are
        // treated as content, not as a tab in the indentation region.
        var sawBlankLine = false
        while true {
            guard let c = reader.peek() else {
                throw scannerError("unterminated quoted scalar",
                                   line: startLine, column: startCol, offset: startOffset)
            }
            if c == quote {
                reader.advance()
                // In single-quoted, '' is an escaped quote.
                if style == .singleQuoted, reader.peek() == "'" {
                    reader.advance()
                    value.append("'")
                    continue
                }
                break
            }
            if c == "\n" || c == "\r" {
                // Fold line breaks. A run of N line breaks folds to N-1
                // line breaks (a single break folds to a space). Leading
                // whitespace on the following line is removed.
                var breaks = 0
                while true {
                    if breaks == 0 {
                        // Consume trailing blanks on the current line.
                        while let t = reader.peek(), t == " " || t == "\t" {
                            reader.advance()
                        }
                    } else {
                        if breaks >= 2 {
                            // A blank line separated the content lines, so
                            // a tab at the start of a later line is content
                            // indentation, not a tab in the indentation
                            // region.
                            sawBlankLine = true
                        }
                        // After a single break, a tab with no spaces before
                        // it is a tab in the indentation region and is not
                        // allowed. Only applies when no blank line separated
                        // the content lines.
                        if !sawBlankLine, breaks == 1, reader.peek() == "\t" {
                            throw scannerError("tab in indentation region",
                                               line: reader.line, column: reader.column,
                                               offset: reader.byteOffset)
                        }
                        // Consume leading blanks on the content line.
                        while let t = reader.peek(), t == " " || t == "\t" {
                            reader.advance()
                        }
                        // A continuation line of a multi-line quoted scalar
                        // in block context must be indented more than the
                        // current block indentation (QB6E). The first
                        // non-blank character of the line must be at a
                        // column strictly greater than `indent`.
                        if flowLevel == 0, let c = reader.peek(),
                           c != "\n", c != "\r" {
                            let col = reader.column - 1
                            if col <= indent {
                                throw scannerError(
                                    "wrong indented multiline quoted scalar",
                                    line: reader.line, column: reader.column,
                                    offset: reader.byteOffset)
                            }
                        }
                    }
                    guard let n = reader.peek(), n == "\n" || n == "\r" else {
                        break
                    }
                    reader.advance()
                    breaks += 1
                }
                // A document indicator on the next line is not part of a
                // quoted scalar; the scalar is unterminated.
                if isDocumentIndicatorAhead() {
                    throw scannerError("unterminated quoted scalar",
                                       line: reader.line, column: reader.column,
                                       offset: reader.byteOffset)
                }
                if breaks == 1 {
                    value.append(" ")
                } else {
                    value.append(String(repeating: "\n", count: breaks - 1))
                }
                continue
            }
            if style == .doubleQuoted, c == "\\" {
                reader.advance()
                guard let e = reader.peek() else {
                    throw scannerError("unterminated escape",
                                       line: reader.line, column: reader.column,
                                       offset: reader.byteOffset)
                }
                reader.advance()
                switch e {
                case "0": value.append("\0")
                case "a": value.append("\u{07}")
                case "b": value.append("\u{08}")
                case "t", "\t": value.append("\t")
                case "n": value.append("\n")
                case "v": value.append("\u{0B}")
                case "f": value.append("\u{0C}")
                case "r": value.append("\r")
                case "e": value.append("\u{1B}")
                case " ": value.append(" ")
                case "\"": value.append("\"")
                case "/": value.append("/")
                case "\\": value.append("\\")
                case "N": value.append("\u{85}")
                case "_": value.append("\u{A0}")
                case "L": value.append("\u{2028}")
                case "P": value.append("\u{2029}")
                case "\n", "\r":
                    // Line continuation (spec 7.5): the backslash and the
                    // line break are removed, along with any following line
                    // breaks and the leading whitespace of the next line.
                    // The first break (`e`) was already consumed above.
                    while let n = reader.peek(), n == "\n" || n == "\r" {
                        reader.advance()
                    }
                    while let n = reader.peek(), n == " " || n == "\t" {
                        reader.advance()
                    }
                case "x":
                    value.append(try hexEscape(n: 2))
                case "u":
                    value.append(try hexEscape(n: 4))
                case "U":
                    value.append(try hexEscape(n: 8))
                default:
                    throw scannerError("unknown escape \\(e)",
                                       line: reader.line, column: reader.column,
                                       offset: reader.byteOffset)
                }
                continue
            }
            if c == " " || c == "\t" {
                // Trailing whitespace before a line break is folded (it
                // becomes part of the fold, not content). Skip it here so
                // the line-break handling below folds it; otherwise it
                // would be appended to the value.
                var i = 1
                var trailing = true
                while let n = reader.peek(i) {
                    if n == " " || n == "\t" {
                        i += 1
                        continue
                    }
                    trailing = (n == "\n" || n == "\r")
                    break
                }
                if trailing {
                    reader.advance()
                    continue
                }
            }
            value.append(c)
            reader.advance()
        }
        if reader.peek() == "#" {
            throw scannerError("invalid comment after scalar",
                               line: reader.line, column: reader.column,
                               offset: reader.byteOffset)
        }
        tokens.append(.scalar(value: value, style: style))
        appendContentMark(start: startOffset)
    }

    /// Read an `x`/`u`/`U` hex escape of `n` hex digits.
    private func hexEscape(n: Int) throws -> Character {
        var hex = ""
        for _ in 0..<n {
            guard let h = reader.peek(), h.isHexDigit else {
                throw scannerError("bad hex escape",
                                   line: reader.line, column: reader.column,
                                   offset: reader.byteOffset)
            }
            hex.append(h)
            reader.advance()
        }
        guard let value = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(value) else {
            throw scannerError("bad hex escape value",
                               line: reader.line, column: reader.column,
                               offset: reader.byteOffset)
        }
        return Character(scalar)
    }

    /// Fetch an anchor (`&name`) or alias (`*name`).
    func fetchAnchor(_ kind: AnchorKind) throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        reader.advance() // consume & or *
        var name = ""
        while let c = reader.peek() {
            // The anchor name is a run of non-blank, non-break characters
            // that are not flow indicators. A `:` or `?` is part of the
            // name (the test-suite oracles include them — W5VH, Y2GN, 2SXE).
            if reader.isBlankOrBreak(c) || c == "," || c == "]" || c == "}" {
                break
            }
            name.append(c)
            reader.advance()
        }
        if name.isEmpty {
            throw scannerError("empty anchor",
                               line: startLine, column: startCol, offset: startOffset)
        }
        switch kind {
        case .anchor: tokens.append(.anchor(anchor: name))
        case .alias: tokens.append(.alias(anchor: name))
        }
        appendContentMark(start: startOffset)
    }

    /// Fetch a tag token.
    func fetchTag() throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        reader.advance() // consume !
        // Verbatim tag: !<uri>
        if reader.peek() == "<" {
            reader.advance()
            var uri = ""
            while let c = reader.peek(), c != ">" {
                uri.append(c)
                reader.advance()
            }
            guard reader.peek() == ">" else {
                throw scannerError("unterminated verbatim tag",
                                   line: startLine, column: startCol, offset: startOffset)
            }
            reader.advance()
            tokens.append(.tag(handle: nil, suffix: uri))
            appendContentMark(start: startOffset)
            return
        }
        // Read the tag body (handle and/or suffix). In flow context the body
        // also stops at a flow indicator (`,` `]` `}`), matching the plain
        // scalar rule; in block context a tag may contain those characters.
        var body = ""
        while let c = reader.peek() {
            if reader.isBlankOrBreak(c) { break }
            if flowLevel > 0 && (c == "," || c == "]" || c == "}") { break }
            body.append(c)
            reader.advance()
        }
        // Split handle from suffix. `body` is the text after the leading `!`.
        // A tag handle is `!` + ns-char* + `!` (spec 6.5.1): the first `!`
        // inside `body` terminates the handle, so the handle includes that
        // `!`. `!!foo` → handle `!!`, suffix `foo`; `!h!sfx` → handle `!h!`,
        // suffix `sfx`. If there is no second `!`, the global handle `!`
        // applies and the whole body is the suffix: `!foo` → handle `!`,
        // suffix `foo`; `!` alone → handle `!`, empty suffix. (A verbatim
        // `!<uri>` tag is handled above and keeps `handle: nil`.)
        let (handle, suffix): (String, String)
        if let bang = body.firstIndex(of: "!") {
            handle = "!" + String(body[body.startIndex...bang])
            suffix = String(body[body.index(after: bang)...])
        } else {
            handle = "!"
            suffix = body
        }
        // The suffix is a URI (spec 6.5.1). A non-empty suffix must consist
        // only of URI characters; a character outside that set (for example
        // `{` or `}`) is not a valid tag, so scanning fails. An empty suffix
        // (a bare handle such as `!` or `!!`) is allowed.
        if !suffix.isEmpty {
            for c in suffix where !c.isTagUriChar {
                throw scannerError(
                    "found a character that cannot appear in a tag suffix",
                    line: startLine, column: startCol, offset: startOffset)
            }
        }
        tokens.append(.tag(handle: handle, suffix: suffix))
        appendContentMark(start: startOffset)
    }

    /// Fetch a block scalar (`|` or `>`).
    func fetchBlockScalar() throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        let indicator = reader.peek()!
        reader.advance() // consume | or >
        // Optional chomping and indentation indicators.
        var chomp: Chomp = .clip
        var explicitIndent: Int? = nil
        while let c = reader.peek() {
            if c == "-" || c == "+" {
                chomp = (c == "-") ? .strip : .keep
                reader.advance()
            } else if c.isNumber {
                let d = Int(String(c))!
                if d == 0 {
                    throw scannerError("invalid block scalar indent",
                                       line: reader.line, column: reader.column,
                                       offset: reader.byteOffset)
                }
                explicitIndent = d
                reader.advance()
            } else {
                break
            }
        }
        // Skip to end of line. Only blanks, a comment (preceded by blanks),
        // or a line break are allowed after the indicator; any other
        // character is malformed.
        var seenWhitespaceOrChomp = false
        while let c = reader.peek(), c != "\n", c != "\r" {
            if c == " " || c == "\t" {
                seenWhitespaceOrChomp = true
            } else if c == "#" && seenWhitespaceOrChomp {
                while let c2 = reader.peek(), c2 != "\n", c2 != "\r" { reader.advance() }
                break
            } else if c == "#" {
                throw scannerError(
                    "comment without whitespace after block scalar indicator",
                    line: reader.line, column: reader.column,
                    offset: reader.byteOffset)
            } else {
                throw scannerError(
                    "expected a comment or a line break after block scalar indicator",
                    line: reader.line, column: reader.column,
                    offset: reader.byteOffset)
            }
            reader.advance()
        }
        if let c = reader.peek(), c == "\n" || c == "\r" {
            reader.advance()
        }
        // Determine the indentation. If there is no explicit indicator, the
        // block's indentation is detected from the first non-blank line of
        // the content (the YAML spec rule). Blank lines before that line are
        // skipped; once detected, blank lines are captured as content.
        //
        // With an explicit indentation indicator the block's indentation is
        // the indicator relative to the parent node: the parent's indentation
        // (at least 0 for a top-level block) plus the indicator. A content
        // line indented less than that ends the block (it is empty); a line
        // indented at or beyond it is content, with the extra indentation
        // preserved.
        let parentIndent = indent
        var baseIndent: Int? = explicitIndent.map { max(parentIndent, 0) + $0 }
        var indentDetected = explicitIndent != nil
        var lines: [String] = []
        var skippedBlankIndent = 0
        var leadingBlanks = 0
        while true {
            // Compute this line's indentation by peeking ahead, without
            // consuming, so we can stop cleanly at the terminating line.
            var lineIndent = 0
            var n = 0
            while let c = reader.peek(n), c == " " {
                lineIndent += 1
                n += 1
            }
            let firstNonSpace = reader.peek(n)
            // A tab in the indentation region is not allowed.
            if let bi = baseIndent {
                for i in 0..<bi {
                    if reader.peek(i) == "\t" {
                        throw scannerError(
                            "found character that cannot start any token",
                            line: reader.line, column: i + 1,
                            offset: reader.byteOffset + i)
                    }
                }
            } else if firstNonSpace == "\t" && n == 0 {
                throw scannerError(
                    "found character that cannot start any token",
                    line: reader.line, column: 1,
                    offset: reader.byteOffset)
            }
            if firstNonSpace == nil {
                // A whitespace-only line at EOF (no trailing line break) is
                // still a blank line of the block.
                if n > 0 {
                    if baseIndent == nil {
                        if n > skippedBlankIndent { skippedBlankIndent = n }
                        leadingBlanks += 1
                    } else {
                        // A blank line indented beyond the block's
                        // indentation keeps its excess spaces as content,
                        // matching the normal blank-line branch.
                        let bi = baseIndent ?? 0
                        let excess = n > bi ? String(repeating: " ", count: n - bi) : ""
                        lines.append(excess)
                    }
                    for _ in 0..<n { reader.advance() }
                }
                break
            }
            if firstNonSpace == "\n" || firstNonSpace == "\r" {
                // Blank line.
                if baseIndent == nil {
                    // Blank lines before the first non-blank line are
                    // recorded so we can validate their indentation once the
                    // first non-blank line is detected.
                    if n > skippedBlankIndent { skippedBlankIndent = n }
                    leadingBlanks += 1
                    for _ in 0..<n { reader.advance() }
                    reader.advance()
                    continue
                }
                // A blank line indented beyond the block's indentation is
                // not part of the block.
                // Blank lines are always captured as content.
                // Capture the blank line as content.
                for _ in 0..<n { reader.advance() }
                reader.advance()
                let bi = baseIndent ?? 0
                let excess = n > bi ? String(repeating: " ", count: n - bi) : ""
                lines.append(excess)
                continue
            }
            // First non-blank line. Without an explicit indicator the block's
            // indentation is this line's indentation, which must exceed the
            // parent's; a first non-blank line at or below the parent's
            // indentation is not part of the block, so the block is empty and
            // ends here. With an explicit indicator the indentation is already
            // fixed, so a first non-blank line indented below it simply ends
            // the (empty) block via the termination check below.
            if !indentDetected {
                if lineIndent <= parentIndent {
                    break
                }
                baseIndent = lineIndent
                if skippedBlankIndent > lineIndent {
                    throw scannerError(
                        "blank line indented beyond the block's indentation",
                        line: reader.line, column: 1,
                        offset: reader.byteOffset)
                }
                indentDetected = true
            }
            // A non-blank line indented less than the block ends the block.
            if lineIndent < baseIndent! {
                break
            }
            // A document marker (--- or ...) at the block's indent ends the
            // block; the marker is not part of the scalar content.
            if lineIndent == baseIndent! {
                var m = 0
                var isDocMarker = false
                if reader.peek(n) == "." {
                    while m < 3 && reader.peek(n + m) == "." { m += 1 }
                    if m == 3 {
                        let after = reader.peek(n + 3)
                        if after == nil || after == " " || after == "\t"
                            || after == "\n" || after == "\r" {
                            isDocMarker = true
                        }
                    }
                } else if reader.peek(n) == "-" {
                    while m < 3 && reader.peek(n + m) == "-" { m += 1 }
                    if m == 3 {
                        let after = reader.peek(n + 3)
                        if after == nil || after == " " || after == "\t"
                            || after == "\n" || after == "\r" {
                            isDocMarker = true
                        }
                    }
                }
                if isDocMarker {
                    break
                }
            }
            // Consume the line, stripping only the block's indentation so
            // that extra leading whitespace is preserved in the content.
            let toConsume = min(n, baseIndent!)
            for _ in 0..<toConsume { reader.advance() }
            var line = ""
            while let c = reader.peek(), c != "\n", c != "\r" {
                line.append(c)
                reader.advance()
            }
            if let c = reader.peek(), c == "\n" || c == "\r" {
                reader.advance()
            }
            lines.append(line)
        }
        let style: ScalarStyle = (indicator == "|") ? .literal : .folded
        // If no non-blank line was ever detected, the block has no content
        // lines; the leading blank lines are the trailing blank lines that
        // keep chomping preserves. Otherwise, the blank lines before the
        // first content line are leading line breaks of the scalar (the
        // break after the indicator line was already consumed), so they are
        // prepended as empty content lines.
        let finalLines: [String]
        if !indentDetected {
            finalLines = Array(repeating: "", count: leadingBlanks)
        } else {
            finalLines = Array(repeating: "", count: leadingBlanks) + lines
        }
        let value = assembleBlockScalar(lines: finalLines, style: style, chomp: chomp)
        tokens.append(.scalar(value: value, style: style))
        appendContentMark(start: startOffset)
    }

    enum Chomp { case clip, strip, keep }

    private func assembleBlockScalar(lines: [String], style: ScalarStyle, chomp: Chomp) -> String {
        // The scanning loop already stripped the block's indentation from
        // each content line, preserving any extra leading whitespace. No
        // further dedenting is needed.

        // Separate trailing blank lines from the content lines.
        var content = lines
        var trailingBlanks = 0
        while content.last?.isEmpty == true {
            content.removeLast()
            trailingBlanks += 1
        }

        // Build the base content (without the final newline).
        let base: String
        if style == .literal {
            base = content.joined(separator: "\n")
        } else {
            // Folded: a line break between two content lines folds to a
            // space, unless it is adjacent to a blank line or to a line that
            // carries leading whitespace beyond the block indentation, in
            // which case it is preserved. A run of N blank lines yields N
            // line breaks; if either neighbouring content line has leading
            // whitespace, one more line break is preserved.
            func hasLeading(_ s: String) -> Bool {
                guard let f = s.first else { return false }
                return f == " " || f == "\t"
            }
            var out = ""
            var prevNonBlank: String? = nil
            var blankCount = 0
            for l in content {
                if l.isEmpty {
                    blankCount += 1
                } else {
                    if let prev = prevNonBlank {
                        let extra = (hasLeading(prev) || hasLeading(l)) ? 1 : 0
                        let newlines = blankCount + extra
                        if newlines == 0 {
                            out += " "
                        } else {
                            out += String(repeating: "\n", count: newlines)
                        }
                    } else if blankCount > 0 {
                        out += String(repeating: "\n", count: blankCount)
                    }
                    out += l
                    prevNonBlank = l
                    blankCount = 0
                }
            }
            base = out
        }

        // Apply chomping to the final newline(s).
        switch chomp {
        case .strip:
            return base
        case .clip:
            return base.isEmpty ? "" : base + "\n"
        case .keep:
            if base.isEmpty {
                return trailingBlanks > 0 ? String(repeating: "\n", count: trailingBlanks) : ""
            }
            return base + String(repeating: "\n", count: trailingBlanks + 1)
        }
    }
}

/// A scanner error with position information.
public struct ScannerError: Error, Equatable {
    public let message: String
    public let line: Int
    public let column: Int
    public let byteOffset: Int
}

extension Scanner {
    func scannerError(_ message: String, line: Int, column: Int, offset: Int) -> ScannerError {
        ScannerError(message: message, line: line, column: column, byteOffset: offset)
    }
}

extension Character {
    var isHexDigit: Bool {
        "0123456789abcdefABCDEF".contains(self)
    }

    /// Whether the character may appear in a tag suffix (a URI, spec 6.5.1).
    /// The set is the URI characters the spec allows: alphanumerics plus
    /// `-;/?:@&=+$_.!~*'()%`. A character outside this set (for example
    /// `{`, `}`, `,`, `[`, `]`) is not a valid tag suffix. Flow indicators
    /// are allowed only inside a verbatim `!<...>` tag, which is validated
    /// separately.
    var isTagUriChar: Bool {
        isNumber || isLetter || "-;/?:@&=+$_.!~*'()%".contains(self)
    }
}
