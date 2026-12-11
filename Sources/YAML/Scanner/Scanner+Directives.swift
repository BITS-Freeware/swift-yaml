import Foundation

/// Directive fetching for the scanner (`%YAML` and `%TAG`).
extension Scanner {

    func fetchDirective() throws {
        unwindIndent(-1)
        try removePossibleSimpleKey()
        simpleKeysAllowed = false
        let startLine = reader.line
        let startCol = reader.column
        let startOffset = reader.byteOffset
        reader.advance() // consume %
        // Read the directive name.
        var name = ""
        while let c = reader.peek() {
            if reader.isBlankOrBreak(c) { break }
            name.append(c)
            reader.advance()
        }
        // Skip the separating blank.
        while let c = reader.peek(), c == " " || c == "\t" {
            reader.advance()
        }
        switch name {
        case "YAML":
            var major = ""
            var minor = ""
            while let c = reader.peek(), c.isNumber {
                major.append(c); reader.advance()
            }
            guard reader.peek() == "." else {
                throw scannerError("bad %YAML directive",
                                   line: startLine, column: startCol, offset: startOffset)
            }
            reader.advance()
            while let c = reader.peek(), c.isNumber {
                minor.append(c); reader.advance()
            }
            guard let maj = Int(major), let min = Int(minor) else {
                throw scannerError("bad %YAML version",
                                   line: startLine, column: startCol, offset: startOffset)
            }
            tokens.append(.versionDirective(major: maj, minor: min))
            appendContentMark(start: startOffset)
        case "TAG":
            var handle = ""
            while let c = reader.peek() {
                if reader.isBlankOrBreak(c) { break }
                handle.append(c); reader.advance()
            }
            while let c = reader.peek(), c == " " || c == "\t" {
                reader.advance()
            }
            var prefix = ""
            while let c = reader.peek() {
                if reader.isBlankOrBreak(c) { break }
                prefix.append(c); reader.advance()
            }
            tokens.append(.tagDirective(handle: handle, prefix: prefix))
            appendContentMark(start: startOffset)
        default:
            // Reserved or unknown directives are ignored with a warning
            // (spec 1.2.1). No token is emitted; skip the rest of the line.
            while let c = reader.peek(), c != "\n", c != "\r" { reader.advance() }
            if let c = reader.peek(), c == "\n" || c == "\r" { reader.advance() }
            return
        }
        // A directive must end at a line break (ignoring trailing
        // whitespace and comments). Anything else is malformed.
        // Skip trailing whitespace. A comment or line break must follow.
        // A comment must be preceded by at least one blank; otherwise the
        // directive is malformed.
        var skippedBlank = false
        while let c = reader.peek(), c == " " || c == "\t" { reader.advance(); skippedBlank = true }
        if let c = reader.peek(), c == "#" {
            if !skippedBlank {
                throw scannerError(
                    "directive must end at a line break",
                    line: startLine, column: startCol, offset: startOffset)
            }
            while let c2 = reader.peek(), c2 != "\n", c2 != "\r" { reader.advance() }
        } else if let c = reader.peek(), c != "\n", c != "\r" {
            throw scannerError(
                "directive must end at a line break",
                line: startLine, column: startCol, offset: startOffset)
        }
        if let c = reader.peek(), c == "\n" || c == "\r" {
            reader.advance()
        }
    }
}
