import Foundation

/// The scanner: turns a YAML input into a flat sequence of `Token`s.
///
/// It is a cursor over the input with a small token queue. `next()` returns
/// the next token, fetching more as needed. Errors are reported as
/// `Token.error` carrying line, column and byte offset.
public final class Scanner {
    public let reader: Reader
    var tokens: [Token] = []
    private var tokensParsed = 0
    private var streamStartFetched = false
    private var streamEndFetched = false

    /// The current indentation stack (block context).
    var indent: Int = -1
    private var indents: [Int] = []

    /// The simple key currently being tracked, if any.
    private var simpleKey: SimpleKey?
    private var simpleKeysAllowed = true
    /// The 0-based column where the last potential simple key started.
    /// Used by the value indicator to determine the block indent.
    var lastKeyColumn: Int?

    /// The current flow nesting depth (0 = block context).
    var flowLevel = 0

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
        // Skip whitespace and comments between tokens.
        try skipToNextToken()
        // Unwind indentation: if the current column is less than the block
        // indent, pop the indent stack (matching PyYAML's unwind_indent).
        unwindIndent(reader.column - 1)
        // The stream start must always be emitted first, even for an empty
        // or whitespace-only stream.
        if !streamStartFetched {
            streamStartFetched = true
            tokens.append(.streamStart)
            return
        }
        if reader.isAtEnd {
            if !streamEndFetched {
                streamEndFetched = true
                tokens.append(.streamEnd)
            }
            return
        }
        try fetchNextToken()
    }

    /// Increase the block indentation if the column is greater than the
    /// current indent. Returns true if the indent was increased.
    private func addIndent(_ column: Int) -> Bool {
        guard indent < column else { return false }
        indents.append(indent)
        indent = column
        return true
    }

    /// Decrease the block indentation to the given column, popping the
    /// indent stack as needed. In flow context, indentation is ignored.
    private func unwindIndent(_ column: Int) {
        guard flowLevel == 0 else { return }
        while indent > column {
            indent = indents.popLast() ?? -1
        }
    }

    /// Consume blanks, line breaks and comments until a token begins.
    private func skipToNextToken() throws {
        while true {
            guard let c = reader.peek() else { return }
            if c == " " || c == "\t" {
                reader.advance()
            } else if c == "#" {
                // Comment: skip to end of line.
                while let ch = reader.peek(), ch != "\n", ch != "\r" {
                    reader.advance()
                }
            } else if c == "\n" || c == "\r" {
                reader.advance()
            } else {
                return
            }
        }
    }

    /// Fetch a single token based on the current character.
    private func fetchNextToken() throws {
        guard let c = reader.peek() else {
            tokens.append(.streamEnd)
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
            reader.advance()
            flowLevel += 1
            tokens.append(.flowSequenceStart)
        case "{":
            reader.advance()
            flowLevel += 1
            tokens.append(.flowMappingStart)
        case "]":
            reader.advance()
            flowLevel -= 1
            tokens.append(.flowSequenceEnd)
        case "}":
            reader.advance()
            flowLevel -= 1
            tokens.append(.flowMappingEnd)
        case ",":
            reader.advance()
            tokens.append(.flowEntry)
        case "-":
            if isBlockEntry() {
                if flowLevel == 0 {
                    _ = addIndent(reader.column - 1)
                }
                reader.advance()
                tokens.append(.blockEntry)
            } else {
                try fetchPlainScalar()
            }
        case "?":
            if isIndicatorFollowedByBlank() {
                if flowLevel == 0 {
                    _ = addIndent(reader.column - 1)
                }
                reader.advance()
                tokens.append(.key)
            } else {
                try fetchPlainScalar()
            }
        case ":":
            if isValueIndicator() {
                if flowLevel == 0 {
                    // Use the key's column (PyYAML's key.column) for the
                    // indent, not the `:` column.
                    _ = addIndent(lastKeyColumn ?? (reader.column - 1))
                }
                reader.advance()
                tokens.append(.value)
            } else {
                try fetchPlainScalar()
            }
        case "*":
            try fetchAnchor(.alias)
        case "&":
            try fetchAnchor(.anchor)
        case "!":
            try fetchTag()
        case "|", ">":
            try fetchBlockScalar()
        case "'":
            try fetchFlowScalar(.singleQuoted)
        case "\"":
            try fetchFlowScalar(.doubleQuoted)
        default:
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

    /// Whether a `:` is a value indicator: followed by a blank/break (or, in
    /// flow context, any character). For the scanner we treat `:` followed by
    /// a blank/break as a value indicator; a `:` inside a plain scalar is
    /// part of the scalar.
    private func isValueIndicator() -> Bool {
        guard let n = reader.peek(1) else { return true }
        return reader.isBlankOrBreak(n)
    }

    private func fetchDocumentIndicator(_ kind: Token) throws {
        // Consume the three characters.
        reader.advance(); reader.advance(); reader.advance()
        tokens.append(kind)
    }
}

/// A tracked simple key (for the parser; the scanner records it).
struct SimpleKey {
    var tokenNumber: Int
    var mark: Int
    var line: Int
    var column: Int
}
