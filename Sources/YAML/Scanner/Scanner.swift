import Foundation

/// The scanner: turns a YAML input into a flat sequence of `Token`s.
///
/// It is a cursor over the input with a small token queue. `next()` returns
/// the next token, fetching more as needed. Errors are reported as
/// `Token.error` carrying line, column and byte offset.
public final class Scanner {
    public let reader: Reader
    var tokens: [Token] = []
    /// Parallel to `tokens`: the byte span of each queued token.
    var tokenMarks: [TokenMark] = []
    /// Marks in consumption order, filled by `next()`.
    var consumedMarks: [TokenMark] = []
    private var tokensParsed = 0

    /// Append a synthetic mark (start == end) for a token that has no
    /// source text of its own (`.streamStart`, `.streamEnd`, `.blockEnd`,
    /// `.key`, `.value`, `.blockMappingStart`, `.blockSequenceStart`).
    func appendSyntheticMark() {
        let off = reader.byteOffset
        tokenMarks.append(TokenMark(start: off, end: off, synthetic: true))
    }

    /// Append a content mark covering the token's source text. `start` is
    /// the byte offset of the token's first character; `end` is the offset
    /// one past its last character.
    func appendContentMark(start: Int) {
        tokenMarks.append(TokenMark(start: start, end: reader.byteOffset, synthetic: false))
    }

    /// Append a content mark with an explicit end (used when the reader has
    /// already advanced past the token's true end, e.g. a plain scalar's
    /// trailing blanks).
    func appendContentMark(start: Int, end: Int) {
        tokenMarks.append(TokenMark(start: start, end: end, synthetic: false))
    }

    /// Insert a synthetic mark at `idx` (for retro-inserted `.key` /
    /// `.blockMappingStart` tokens).
    func insertSyntheticMark(at idx: Int) {
        let off = reader.byteOffset
        tokenMarks.insert(TokenMark(start: off, end: off, synthetic: true), at: idx)
    }
    private var streamStartFetched = false
    private var streamEndFetched = false

    /// The current indentation stack (block context).
    var indent: Int = -1
    private var indents: [Int] = []

    /// Possible simple keys, keyed by flow level. A simple key is a scalar,
    /// anchor, tag, or flow-collection-start that may be followed by a value
    /// indicator (`:`) on the same line. The value indicator consumes the
    /// pending key and, in block context, opens a block mapping.
    var possibleSimpleKeys: [Int: SimpleKey] = [:]
    var simpleKeysAllowed = true
    /// True if the most recently consumed token was a flow-collection end
    /// (`}` or `]`). A flow collection in key position is followed by a
    /// value indicator, which is valid even though `simpleKeysAllowed` is
    /// false after the flow end.
    var lastConsumedWasFlowEnd = false
    /// True when the most recently fetched plain scalar spanned more than one line.
    var lastPlainScalarWasMultiLine = false

    /// The current flow nesting depth (0 = block context).
    var flowLevel = 0
    /// The bracket kind for each nesting level ("[" = sequence, "{" = mapping).
    var flowKinds: [Character] = []
    /// Minimum 1-based content column required on each content line for
    /// the current innermost flow level.
    var flowMinColumns: [Int] = []
    /// The content column (1-based) of the current line, or nil at a newline.
    var lineContentColumn: Int? = nil

    public init(_ bytes: [UInt8]) throws {
        self.reader = try Reader.decode(bytes)
    }

    public init(_ string: String) throws {
        self.reader = try Reader.decode(Array(string.utf8))
    }

    /// Fetch and return the next token.
    public func next() throws -> Token {
        while tokens.isEmpty {
            try fetchMoreTokens()
        }
        let t = tokens.removeFirst()
        let m = tokenMarks.removeFirst()
        consumedMarks.append(m)
        lastConsumedWasFlowEnd = (t == .flowMappingEnd || t == .flowSequenceEnd)
        tokensParsed += 1
        return t
    }

    /// Fetch all tokens up to and including the end of stream.
    public func all() throws -> [Token] {
        var out: [Token] = []
        while true {
            let t = try next()
            out.append(t)
            if case .streamEnd = t { break }
        }
        return out
    }

    private func fetchMoreTokens() throws {
        // The stream start must always be emitted first, even for an empty
        // or whitespace-only stream.
        if !streamStartFetched {
            streamStartFetched = true
            tokens.append(.streamStart)
            appendSyntheticMark()
            return
        }
        // Fetch tokens until the queue holds a token that is not a pending
        // simple key. While the next token to be consumed is a potential
        // simple key, we must scan ahead (to the value indicator) so the KEY
        // token can be inserted before the key scalar is consumed by the
        // parser (libyaml's need_more_tokens loop).
        while true {
            // Skip whitespace and comments between tokens.
            try skipToNextToken()
            // Remove obsolete possible simple keys (they must be on the
            // current line and no longer than 1024 characters).
            try removeStaleSimpleKeys()
            // Unwind indentation: if the current column is less than the
            // block indent, pop the indent stack and emit blockEnd.
            unwindIndent(reader.column - 1)
            if reader.isAtEnd {
                if !streamEndFetched {
                    streamEndFetched = true
                    // Close any open block collections before the stream end.
                    unwindIndent(-1)
                    try removePossibleSimpleKey()
                    simpleKeysAllowed = false
                    tokens.append(.streamEnd)
                    appendSyntheticMark()
                }
                return
            }
            // If the next token to be consumed is a pending simple key, fetch
            // the value indicator first so the KEY token can be inserted
            // before the key scalar is consumed.
            if needMoreTokens() {
                try fetchNextToken()
                continue
            }
            try fetchNextToken()
            if !needMoreTokens() { break }
        }
    }

    /// Whether more tokens must be fetched: a pending simple key's first token
    /// is still in the buffer (not yet consumed), so the value indicator must
    /// be scanned to insert the KEY token before the key token is consumed.
    /// This must hold for a key at *any* flow level, not just the current one:
    /// a flow collection used as a key (e.g. `[flow]: block`) saves its key at
    /// the outer level while the scanner is inside the collection.
    private func needMoreTokens() -> Bool {
        for key in possibleSimpleKeys.values where key.tokenNumber >= tokensParsed {
            return true
        }
        return false
    }

    /// Increase the block indentation if the column is greater than the
    /// current indent. Returns true if the indent was increased.
    func addIndent(_ column: Int) -> Bool {
        guard indent < column else { return false }
        indents.append(indent)
        indent = column
        return true
    }

    /// Decrease the block indentation to the given column, popping the
    /// indent stack and emitting a blockEnd for each level closed. In flow
    /// context, indentation is ignored.
    func unwindIndent(_ column: Int) {
        guard flowLevel == 0 else { return }
        while indent > column {
            indent = indents.popLast() ?? -1
            tokens.append(.blockEnd)
            appendSyntheticMark()
        }
    }

    // MARK: - Simple keys

    /// Record that the next token may start a simple key. Called before
    /// emitting a scalar, anchor, tag, or flow-collection-start token.
    func savePossibleSimpleKey() throws {
        guard simpleKeysAllowed else { return }
        // A simple key is required when it is at the current block indent
        // (it must be followed by a value indicator on the same line).
        let required = flowLevel == 0 && indent == (reader.column - 1)
        try removePossibleSimpleKey()
        let tokenNumber = tokensParsed + tokens.count
        let key = SimpleKey(
            tokenNumber: tokenNumber,
            required: required,
            mark: reader.byteOffset,
            line: reader.line,
            column: reader.column - 1
        )
        possibleSimpleKeys[flowLevel] = key
    }

    /// Remove the possible simple key at the current flow level. Throws if
    /// the key was required (it must be followed by a value indicator).
    func removePossibleSimpleKey() throws {
        guard let key = possibleSimpleKeys[flowLevel] else { return }
        if key.required {
            throw scannerError(
                "while scanning a simple key",
                line: key.line, column: key.column + 1, offset: key.mark
            )
        }
        possibleSimpleKeys[flowLevel] = nil
    }

    /// Remove possible simple keys that are no longer valid: they must be on
    /// the current line and no longer than 1024 characters.
    private func removeStaleSimpleKeys() throws {
        for (level, key) in possibleSimpleKeys {
            if key.line != reader.line
                || reader.byteOffset - key.mark > 1024 {
                if key.required {
                    throw scannerError(
                        "while scanning a simple key",
                        line: key.line, column: key.column + 1, offset: key.mark
                    )
                }
                // A stale flow-level key is kept: it must not be dropped
                // silently — when the value indicator arrives on a later
                // line, the ":" case throws "mapping values are not allowed
                // here". Block-level stale keys are dropped.
                if level > 0 && key.line != reader.line { continue }
                possibleSimpleKeys[level] = nil
            }
        }
    }

    /// Consume blanks, line breaks and comments until a token begins.
    ///
    /// In block context, a line break resets `simpleKeysAllowed` so that a
    /// new key may begin on the next line (libyaml sets simple_key_allowed
    /// to 1 at the start of a line).
    /// Whether the remainder of the current line (from the cursor) has any
    /// character other than a space, tab, or comment-only line content.
    private func restOfLineHasContent() -> Bool {
        var i = 0
        while let c = reader.peek(i) {
            if c == "\n" || c == "\r" { return false }
            if c != " " && c != "\t" { return true }
            i += 1
        }
        return false
    }

    /// Whether a tab at the cursor is in a key position: i.e. it is followed
    /// (after spaces) by a block structural token (`-`, `?`, `:`) or by a
    /// plain-scalar key (a plain scalar followed by `:`). Tabs in key
    /// positions are errors; tabs in value positions (before plain values,
    /// flow collections, quoted scalars, block scalars, comments, or EOL)
    /// are legal.
    private func tabIsInKeyPosition() -> Bool {
        var i = 1
        while let c = reader.peek(i), c == " " {
            i += 1
        }
        guard let c = reader.peek(i) else { return false }
        // Block structural tokens are key positions. `-` is only a block
        // entry if followed by a blank, EOL, or `#`; otherwise it is part
        // of a plain scalar (e.g. `-1`).
        if c == "-" {
            let next = reader.peek(i + 1)
            if next == nil || next == " " || next == "\t"
                || next == "\n" || next == "\r" || next == "#" {
                return true
            }
            return false
        }
        if c == "?" || c == ":" {
            return true
        }
        // A plain scalar is a key if it is followed by `:`.
        var j = i
        while let ch = reader.peek(j) {
            if ch == "\n" || ch == "\r" { return false }
            if ch == ":" {
                let next = reader.peek(j + 1)
                if next == nil || next == " " || next == "\t"
                    || next == "\n" || next == "\r" {
                    return true
                }
                return false
            }
            if ch == "#" { return false }
            if ch == "[" || ch == "]" || ch == "{" || ch == "}"
                || ch == "," {
                return false
            }
            j += 1
        }
        return false
    }

    /// Whether a tab at column 1 is followed (after spaces and tabs) by a
    /// plain scalar, i.e. by anything other than a flow indicator (`[`,
    /// `]`, `{`, `}`), a comment, or end of line. Tabs at column 1 in this
    /// position are errors (they act as indentation, which YAML forbids).
    private func tabFollowedByPlainScalar() -> Bool {
        var i = 1
        while let c = reader.peek(i) {
            if c == " " || c == "\t" {
                i += 1
                continue
            }
            break
        }
        guard let c = reader.peek(i) else { return false }
        if c == "\n" || c == "\r" { return false }
        if c == "#" { return false }
        if c == "[" || c == "]" || c == "{" || c == "}" { return false }
        return true
    }

    private func skipToNextToken() throws {
        while true {
            guard let c = reader.peek() else { return }
            if c == " " {
                reader.advance()
            } else if c == "\t" {
                // A tab is an error when it appears in a key position:
                // i.e. when `simpleKeysAllowed` is true and the tab is
                // followed (after spaces) by a plain scalar or a block
                // structural token (`-`, `?`, `:`). Tabs are legal before
                // flow indicators (`[`, `]`, `{`, `}`), at end of line,
                // or before a comment.
                if (simpleKeysAllowed && tabIsInKeyPosition())
                    || (reader.column == 1 && tabFollowedByPlainScalar()) {
                    throw scannerError(
                        "found character that cannot start any token",
                        line: reader.line, column: reader.column,
                        offset: reader.byteOffset)
                }
                reader.advance()
            } else if c == "#" {
                // Comment: skip to end of line.
                while let ch = reader.peek(), ch != "\n", ch != "\r" {
                    reader.advance()
                }
            } else if c == "\n" || c == "\r" {
                reader.advance()
                lineContentColumn = nil
                // A new line in block context allows a new simple key.
                if flowLevel == 0 {
                    simpleKeysAllowed = true
                }
            } else {
                if lineContentColumn == nil { lineContentColumn = reader.column }
                // In flow context: a content char (not bracket or comma)
                // must be at least as indented as the required column for
                // the innermost open flow.
                if flowLevel > 0, !flowMinColumns.isEmpty,
                   c != "]" && c != "}" && c != "," {
                    if reader.column < flowMinColumns.last! {
                        throw scannerError(
                            "bad indentation of flow collection",
                            line: reader.line, column: reader.column,
                            offset: reader.byteOffset)
                    }
                }
                return
            }
        }
    }

    /// Fetch a single token based on the current character. Only called when
    /// the reader is not at end of input (the caller checks first).
    private func fetchNextToken() throws {
        guard let c = reader.peek() else {
            return
        }

        // A document start `---` or end `...` must be at the start of a line.
        if c == "%" {
            try fetchDirective()
            return
        }
        if c == "-" && reader.peek(1) == "-" && reader.peek(2) == "-"
            && (reader.peek(3).map { reader.isBlankOrBreak($0) } ?? true) {
            try fetchDocumentIndicator(.documentStart)
            return
        }
        if c == "." && reader.peek(1) == "." && reader.peek(2) == "."
            && (reader.peek(3).map { reader.isBlankOrBreak($0) } ?? true) {
            try fetchDocumentIndicator(.documentEnd)
            return
        }
        switch c {
        case "[":
            // The whole flow collection may be a simple key at the outer
            // level (e.g. `[flow]: block`), so record a possible simple key
            // before entering the collection.
            try savePossibleSimpleKey()
            let contentCol = lineContentColumn ?? reader.column
            let bracketCol = reader.column
            let bracketOffset = reader.byteOffset
            reader.advance()
            flowLevel += 1
            flowKinds.append("[")
            flowMinColumns.append(bracketCol > contentCol ? contentCol + 1 : 1)
            simpleKeysAllowed = true
            tokens.append(.flowSequenceStart)
            appendContentMark(start: bracketOffset)
        case "{":
            // The whole flow collection may be a simple key at the outer
            // level (e.g. `{a: b}: c`), so record a possible simple key
            // before entering the collection.
            try savePossibleSimpleKey()
            let contentCol = lineContentColumn ?? reader.column
            let bracketCol = reader.column
            let bracketOffset = reader.byteOffset
            reader.advance()
            flowLevel += 1
            flowKinds.append("{")
            flowMinColumns.append(bracketCol > contentCol ? contentCol + 1 : 1)
            simpleKeysAllowed = true
            tokens.append(.flowMappingStart)
            appendContentMark(start: bracketOffset)
        case "]", "}":
            try removePossibleSimpleKey()
            let bracketOffset = reader.byteOffset
            reader.advance()
            // A comment on the same line as the flow end is invalid.
            if reader.peek() == "#" {
                throw scannerError(
                    "invalid comment after end of flow collection",
                    line: reader.line, column: reader.column,
                    offset: reader.byteOffset)
            }
            flowLevel -= 1
            if !flowMinColumns.isEmpty { flowMinColumns.removeLast() }
            if !flowKinds.isEmpty { flowKinds.removeLast() }
            simpleKeysAllowed = false
            tokens.append(c == "]" ? .flowSequenceEnd : .flowMappingEnd)
            appendContentMark(start: bracketOffset)
        case ",":
            simpleKeysAllowed = true
            try removePossibleSimpleKey()
            reader.advance()
            // A comment on the same line as the flow entry separator is invalid.
            if reader.peek() == "#" {
                throw scannerError(
                    "invalid comment after comma",
                    line: reader.line, column: reader.column,
                    offset: reader.byteOffset)
            }
            tokens.append(.flowEntry)
            appendSyntheticMark()
        case "-":
            if flowLevel > 0, let n = reader.peek(1), ",[]{}".contains(n) {
                throw scannerError(
                    "a plain scalar in flow context must not start with '-' followed by a flow indicator",
                    line: reader.line, column: reader.column,
                    offset: reader.byteOffset)
            }
            if isBlockEntry() {
                if flowLevel > 0 {
                    throw scannerError(
                        "block sequence entries are not allowed in flow context",
                        line: reader.line, column: reader.column,
                        offset: reader.byteOffset)
                }
                if flowLevel == 0 {
                    if !simpleKeysAllowed {
                        throw scannerError(
                            "sequence entries are not allowed here",
                            line: reader.line, column: reader.column,
                            offset: reader.byteOffset)
                    }
                    if addIndent(reader.column - 1) {
                        tokens.append(.blockSequenceStart)
                        appendSyntheticMark()
                    }
                }
                simpleKeysAllowed = true
                try removePossibleSimpleKey()
                let dashOffset = reader.byteOffset
                reader.advance()
                tokens.append(.blockEntry)
                appendContentMark(start: dashOffset)
            } else {
                try savePossibleSimpleKey()
                simpleKeysAllowed = false
                try fetchPlainScalar()
            }
        case "?":
            if isIndicatorFollowedByBlank() {
                if flowLevel == 0 {
                    if !simpleKeysAllowed {
                        throw scannerError(
                            "mapping keys are not allowed here",
                            line: reader.line, column: reader.column,
                            offset: reader.byteOffset)
                    }
                    if addIndent(reader.column - 1) {
                        tokens.append(.blockMappingStart)
                        appendSyntheticMark()
                    }
                }
                simpleKeysAllowed = flowLevel == 0
                try removePossibleSimpleKey()
                let questionOffset = reader.byteOffset
                reader.advance()
                tokens.append(.key)
                appendContentMark(start: questionOffset)
            } else {
                try savePossibleSimpleKey()
                simpleKeysAllowed = false
                try fetchPlainScalar()
            }
        case ":":
            if isValueIndicator() {
                if lastPlainScalarWasMultiLine && flowLevel == 0 {
                    throw scannerError(
                        "mapping values are not allowed here",
                        line: reader.line, column: reader.column,
                        offset: reader.byteOffset)
                }
                if let key = possibleSimpleKeys[flowLevel] {
                    if flowLevel > 0 && key.line != reader.line
                        && flowKinds.last == "["
                    {
                        throw scannerError(
                            "mapping values are not allowed here",
                            line: reader.line, column: reader.column,
                            offset: reader.byteOffset)
                    }
                    possibleSimpleKeys[flowLevel] = nil
                    let idx = key.tokenNumber - tokensParsed
                    tokens.insert(.key, at: idx)
                    insertSyntheticMark(at: idx)
                    if flowLevel == 0 {
                        if addIndent(key.column) {
                            tokens.insert(.blockMappingStart, at: idx)
                            insertSyntheticMark(at: idx)
                        }
                    }
                    simpleKeysAllowed = false
                } else {
                    if flowLevel == 0 {
                        if !simpleKeysAllowed && !lastConsumedWasFlowEnd {
                            throw scannerError(
                                "mapping values are not allowed here",
                                line: reader.line, column: reader.column,
                                offset: reader.byteOffset)
                        }
                        if addIndent(reader.column - 1) {
                            tokens.append(.blockMappingStart)
                            appendSyntheticMark()
                        }
                    }
                    simpleKeysAllowed = flowLevel == 0
                    try removePossibleSimpleKey()
                }
                let colonOffset = reader.byteOffset
                reader.advance()
                tokens.append(.value)
                appendContentMark(start: colonOffset)
            } else {
                // A stale flow-level simple key (saved on an earlier line)
                // followed by a new plain-scalar on a later line means the
                // key has no value indicator on its own line — reject.
                if let pending = possibleSimpleKeys[flowLevel], pending.line != reader.line {
                    throw scannerError(
                        "mapping values are not allowed here",
                        line: reader.line, column: reader.column,
                        offset: reader.byteOffset)
                }
                try savePossibleSimpleKey()
                simpleKeysAllowed = false
                try fetchPlainScalar()
            }
        case "*":
            try savePossibleSimpleKey()
            simpleKeysAllowed = false
            try fetchAnchor(.alias)
        case "&":
            try savePossibleSimpleKey()
            simpleKeysAllowed = false
            try fetchAnchor(.anchor)
        case "!":
            try savePossibleSimpleKey()
            simpleKeysAllowed = false
            try fetchTag()
        case "|", ">":
            simpleKeysAllowed = true
            try removePossibleSimpleKey()
            try fetchBlockScalar()
        case "'":
            try savePossibleSimpleKey()
            simpleKeysAllowed = false
            try fetchFlowScalar(.singleQuoted)
        case "\"":
            try savePossibleSimpleKey()
            simpleKeysAllowed = false
            try fetchFlowScalar(.doubleQuoted)
        default:
            try savePossibleSimpleKey()
            simpleKeysAllowed = false
            try fetchPlainScalar()
        }
    }

    /// Whether a `-` at the cursor is a block sequence entry (not a plain
    /// scalar): it must be followed by a blank/break or be at end of line.
    private func isBlockEntry() -> Bool {
        guard let c = reader.peek() else { return false }
        guard c == "-" else { return false }
        guard let n = reader.peek(1) else { return true }
        return reader.isBlankOrBreak(n)
    }

    /// Whether the current indicator is followed by a blank or break.
    private func isIndicatorFollowedByBlank() -> Bool {
        guard let n = reader.peek(1) else { return true }
        return reader.isBlankOrBreak(n)
    }

    /// Whether a `:` is a value indicator: followed by a blank/break or, in
    /// flow context, any character.
    private func isValueIndicator() -> Bool {
        guard let n = reader.peek(1) else { return true }
        if reader.isBlankOrBreak(n) { return true }
        // In flow context, a `:` immediately followed by a flow indicator is
        // also a value indicator (e.g. `a:,` or `a:]`).
        if flowLevel > 0 && ",[]{}".contains(n) { return true }
        // In flow context, a `:` at the start of a line (all characters from
        // the line start to the `:` are blanks) is a value indicator even
        // when it is not followed by a blank/break/flow-indicator — e.g.
        // `{ "foo"\n  :bar }` has key `foo` and value `bar`. libyaml treats a
        // `:` at the start of a line as a value indicator in flow.
        if flowLevel > 0 && isAtStartOfLine() { return true }
        // In flow context, a `:` immediately preceded by a closing quote or a
        // flow indicator is a value indicator: a plain scalar cannot end with
        // a quote, so the `:` is a separator, not part of a scalar. e.g.
        // `[ "JSON like":adjacent ]` has key `"JSON like"` and value `adjacent`.
        if flowLevel > 0 {
            if let prev = reader.peek(-1) {
                if prev == "\"" || prev == "'" || prev == "]" || prev == "}" {
                    return true
                }
            }
        }
        return false
    }

    /// Whether the cursor is at the start of a line: every character from the
    /// beginning of the current line up to (but not including) the cursor is
    /// a blank. Returns true at the very start of input.
    private func isAtStartOfLine() -> Bool {
        var i = 1
        while let c = reader.peek(-i) {
            if c == "\n" || c == "\r" { return true }
            if c != " " && c != "\t" { return false }
            i += 1
        }
        return true
    }

    private func fetchDocumentIndicator(_ kind: Token) throws {
        unwindIndent(-1)
        try removePossibleSimpleKey()
        // A document indicator may be followed by the document's first key,
        // so simple keys are allowed after it (libyaml sets simple_key_allowed
        // to 1 here).
        simpleKeysAllowed = true
        reader.advance(); reader.advance(); reader.advance()
        // `---` line may carry the document's first key — but a block mapping
        // whose first key starts on the `---` line is not legal (Ruby/PyYAML
        // both reject). Reject a `:` followed by blank/break/end-of-line outside
        // a quoted region, on a plain scalar start (flow/quote/block-scalar
        // starts are all legal and are skipped).
        if kind == .documentStart {
            var lineChars: [Character] = []
            var i = 0
            while let c = reader.peek(i) {
                if c == "\n" || c == "\r" { break }
                lineChars.append(c); i += 1
            }
            var content = ""
            for c in lineChars {
                if c == "#" && (content.isEmpty || content.last == " " || content.last == "\t") { break }
                content.append(c)
            }
            let arr = Array(content)
            var j = 0
            while j < arr.count && (arr[j] == " " || arr[j] == "\t") { j += 1 }
            let skipFirst: [Character] = ["[", "{", "\"", "'", "|", ">"]
            let skipSearch = j < arr.count && skipFirst.contains(arr[j])
            var quote: Character? = nil
            for k in (skipSearch ? j..<j : j..<arr.count) {
                let c = arr[k]
                if let q = quote {
                    if c == q { quote = nil }
                    continue
                }
                if c == "\"" || c == "'" { quote = c; continue }
                if c == ":" {
                    if k + 1 >= arr.count || arr[k+1] == " " || arr[k+1] == "\t" {
                        throw ScannerError(
                            message: "mapping values are not allowed here",
                            line: reader.line, column: reader.column, byteOffset: reader.byteOffset)
                    }
                    break
                }
            }
        }
        // Content on the same line as the indicator is only legal for
        // `---` (the document's first key). After `...`, anything on the
        // same line is an error.
        if kind == .documentEnd {
            // Whitespace and comments may follow `...` on the same line;
            // anything else is an error.
            while let c = reader.peek(), c == " " || c == "\t" { reader.advance() }
            if let c = reader.peek(), c == "#" {
                while let ch = reader.peek(), ch != "\n", ch != "\r" { reader.advance() }
            }
            if let c = reader.peek(), !reader.isBreak(c) {
                throw ScannerError(
                    message: "unexpected content after document end marker",
                    line: reader.line, column: reader.column, byteOffset: reader.byteOffset)
            }
        }
        tokens.append(kind)
        appendSyntheticMark()
    }
}

/// A tracked simple key (for the parser; the scanner records it).
struct SimpleKey {
    var tokenNumber: Int
    var required: Bool
    var mark: Int
    var line: Int
    var column: Int
}

/// The byte span of a token in the source text. `start` is the offset of
/// the first byte of the token; `end` is the offset one past its last byte.
/// Synthetic tokens (`.streamStart`, `.streamEnd`, `.blockEnd`, `.key`,
/// `.value`, `.blockMappingStart`, `.blockSequenceStart`) have `start == end`
/// and `synthetic == true`.
struct TokenMark {
    var start: Int
    var end: Int
    var synthetic: Bool
}
