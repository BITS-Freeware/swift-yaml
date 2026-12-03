import Foundation

/// Scalar, anchor and tag token fetching for the scanner.
extension Scanner {

    enum AnchorKind { case alias, anchor }

    /// Fetch a plain (unquoted) scalar.
    func fetchPlainScalar() throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        var value = ""
        var atLineStart = false
        while true {
            guard let c = reader.peek() else { break }
            // A plain scalar ends at a line break, at a `: ` (value
            // indicator followed by blank/break), or at a `#` preceded by a
            // blank. In flow context it also ends at flow indicators.
            if c == "\n" || c == "\r" {
                break
            }
            if c == "#" && value.hasSuffix(" ") {
                break
            }
            if c == ":" {
                if let n = reader.peek(1), reader.isBlankOrBreak(n) {
                    break
                }
            }
            // In flow context, a plain scalar ends at a flow indicator.
            if flowLevel > 0 && (c == "," || c == "[" || c == "]" || c == "{" || c == "}") {
                break
            }
            if reader.isBlank(c) {
                // Blanks inside a plain scalar are folded; consume them.
                value.append(c)
                reader.advance()
                continue
            }
            value.append(c)
            reader.advance()
        }
        // Trim trailing blanks (they are not part of the scalar).
        while value.hasSuffix(" ") || value.hasSuffix("\t") {
            value.removeLast()
        }
        if value.isEmpty {
            throw scannerError("unexpected end of plain scalar",
                                line: startLine, column: startCol, offset: startOffset)
        }
        tokens.append(.scalar(value: value, style: .plain))
    }

    /// Fetch a single- or double-quoted flow scalar.
    func fetchFlowScalar(_ style: ScalarStyle) throws {
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        let quote = style == .singleQuoted ? Character("'") : Character("\"")
        reader.advance() // consume opening quote
        var value = ""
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
                // Fold line breaks: a single break becomes a space, runs
                // become a single newline.
                var breaks = 1
                reader.advance()
                while let n = reader.peek(), n == "\n" || n == "\r" {
                    reader.advance()
                    breaks += 1
                }
                // Skip leading blanks on the next line.
                while let n = reader.peek(), n == " " || n == "\t" {
                    reader.advance()
                }
                if breaks > 1 {
                    value.append("\n")
                } else {
                    value.append(" ")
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
            value.append(c)
            reader.advance()
        }
        tokens.append(.scalar(value: value, style: style))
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
            if reader.isBlankOrBreak(c) || c == "," || c == "]" || c == "}"
                || c == ":" || c == "?" {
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
            return
        }
        // Read the tag body (handle and/or suffix).
        var body = ""
        while let c = reader.peek() {
            if reader.isBlankOrBreak(c) { break }
            body.append(c)
            reader.advance()
        }
        // Split handle from suffix at the second `!` if present.
        if let firstBang = body.firstIndex(of: "!") {
            let handle = String(body[body.startIndex...firstBang])
            let suffix = String(body[body.index(after: firstBang)...])
            tokens.append(.tag(handle: handle, suffix: suffix))
        } else {
            tokens.append(.tag(handle: nil, suffix: body))
        }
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
        // Skip to end of line (trailing comment allowed).
        while let c = reader.peek(), c != "\n", c != "\r" {
            reader.advance()
        }
        if let c = reader.peek(), c == "\n" || c == "\r" {
            reader.advance()
        }
        // Determine the indentation.
        let baseIndent = explicitIndent ?? 1
        var lines: [String] = []
        var maxIndent = 0
        // Read the block content.
        while true {
            // Determine the indentation of this line.
            var lineIndent = 0
            while let c = reader.peek(), c == " " {
                reader.advance()
                lineIndent += 1
            }
            if reader.peek() == nil { break }
            if lineIndent < baseIndent && reader.peek() != nil {
                break
            }
            var line = ""
            while let c = reader.peek(), c != "\n", c != "\r" {
                line.append(c)
                reader.advance()
            }
            if let c = reader.peek(), c == "\n" || c == "\r" {
                reader.advance()
            }
            lines.append(line)
            if lineIndent > maxIndent { maxIndent = lineIndent }
        }
        // Trim trailing blank lines according to chomping.
        while lines.last?.isEmpty == true {
            lines.removeLast()
        }
        let style: ScalarStyle = (indicator == "|") ? .literal : .folded
        let value = assembleBlockScalar(lines: lines, style: style, chomp: chomp)
        tokens.append(.scalar(value: value, style: style))
    }

    enum Chomp { case clip, strip, keep }

    private func assembleBlockScalar(lines: [String], style: ScalarStyle, chomp: Chomp) -> String {
        // Remove the common leading indentation.
        let nonEmpty = lines.filter { !$0.isEmpty }
        let common = nonEmpty.isEmpty ? 0 : nonEmpty.map { $0.prefix(while: { $0 == " " }).count }.min() ?? 0
        let dedented = lines.map { String($0.dropFirst(min(common, $0.count))) }
        if style == .literal {
            var out = dedented.joined(separator: "\n")
            switch chomp {
            case .clip: if !out.isEmpty { out += "\n" }
            case .keep: out += "\n"
            case .strip: break
            }
            return out
        } else {
            // Folded: join lines with spaces, blank lines become newlines.
            var out = ""
            var prevBlank = true
            for l in dedented {
                if l.isEmpty {
                    out += "\n"
                    prevBlank = true
                } else {
                    if !prevBlank { out += " " }
                    out += l
                    prevBlank = false
                }
            }
            switch chomp {
            case .clip: if !out.isEmpty { out += "\n" }
            case .keep: out += "\n"
            case .strip: break
            }
            return out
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
}
