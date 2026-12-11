import Foundation
import XCTest
@testable import YAML

/// Parse a JSON document into a `Value`, preserving object key order.
///
/// The suite's `in.json` oracles are JSON. `JSONSerialization` would lose
/// key order (dictionaries are unordered), so this is a small recursive
/// descent parser that builds `Value`s directly, keeping mapping keys in
/// the order they appear.
///
/// Numbers: an integer literal (no `.`, `e`, `E`) becomes `.int`;
/// otherwise `.float`. `NaN` becomes `.float(.nan)`.
enum JSONValue {
    /// Parse the whole document. Throws if the text is not a single valid
    /// JSON value (ignoring surrounding whitespace).
    static func parse(_ text: String) throws -> Value {
        var i = 0
        let chars = Array(text)
        let value = try parseValue(chars, &i)
        skipWhitespace(chars, &i)
        guard i == chars.count else {
            throw ParseError("trailing content at index \(i)")
        }
        return value
    }

    /// Parse a stream of concatenated JSON values (one per document),
    /// skipping whitespace between them. An empty or whitespace-only
    /// stream yields an empty list.
    static func parseAll(_ text: String) throws -> [Value] {
        var i = 0
        let chars = Array(text)
        var values: [Value] = []
        while true {
            skipWhitespace(chars, &i)
            guard i < chars.count else { break }
            values.append(try parseValue(chars, &i))
        }
        return values
    }

    struct ParseError: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
        init(_ message: String) { self.message = message }
    }

    private static func skipWhitespace(_ c: [Character], _ i: inout Int) {
        while i < c.count, c[i] == " " || c[i] == "\t" || c[i] == "\n" || c[i] == "\r" {
            i += 1
        }
    }

    private static func parseValue(_ c: [Character], _ i: inout Int) throws -> Value {
        skipWhitespace(c, &i)
        guard i < c.count else { throw ParseError("unexpected end of input") }
        switch c[i] {
        case "{": return try parseObject(c, &i)
        case "[": return try parseArray(c, &i)
        case "\"": return .string(try parseString(c, &i))
        case "t": try expect(c, &i, "true"); return .bool(true)
        case "f": try expect(c, &i, "false"); return .bool(false)
        case "n":
            if i + 4 <= c.count, Array(c[i..<i+4]) == ["N", "a", "N", "N"] {
                i += 4; return .float(.nan)
            }
            try expect(c, &i, "null"); return .null
        default:
            if c[i] == "-" || c[i].isNumber {
                return try parseNumber(c, &i)
            }
            throw ParseError("unexpected character \(c[i]) at index \(i)")
        }
    }

    private static func expect(_ c: [Character], _ i: inout Int, _ literal: String) throws {
        let n = literal.count
        guard i + n <= c.count, Array(c[i..<i+n]) == Array(literal) else {
            throw ParseError("expected \(literal) at index \(i)")
        }
        i += n
    }

    private static func parseObject(_ c: [Character], _ i: inout Int) throws -> Value {
        i += 1 // consume {
        var entries: [MappingEntry] = []
        skipWhitespace(c, &i)
        if i < c.count, c[i] == "}" { i += 1; return .mapping(entries) }
        while true {
            skipWhitespace(c, &i)
            guard i < c.count, c[i] == "\"" else {
                throw ParseError("expected string key at index \(i)")
            }
            let key = try parseString(c, &i)
            skipWhitespace(c, &i)
            guard i < c.count, c[i] == ":" else {
                throw ParseError("expected ':' at index \(i)")
            }
            i += 1
            let value = try parseValue(c, &i)
            entries.append(MappingEntry(key: .string(key), value: value))
            skipWhitespace(c, &i)
            guard i < c.count else { throw ParseError("unexpected end in object") }
            if c[i] == "," { i += 1; continue }
            if c[i] == "}" { i += 1; break }
            throw ParseError("expected ',' or '}' at index \(i)")
        }
        return .mapping(entries)
    }

    private static func parseArray(_ c: [Character], _ i: inout Int) throws -> Value {
        i += 1 // consume [
        var elements: [Value] = []
        skipWhitespace(c, &i)
        if i < c.count, c[i] == "]" { i += 1; return .sequence(elements) }
        while true {
            let value = try parseValue(c, &i)
            elements.append(value)
            skipWhitespace(c, &i)
            guard i < c.count else { throw ParseError("unexpected end in array") }
            if c[i] == "," { i += 1; continue }
            if c[i] == "]" { i += 1; break }
            throw ParseError("expected ',' or ']' at index \(i)")
        }
        return .sequence(elements)
    }

    private static func parseString(_ c: [Character], _ i: inout Int) throws -> String {
        i += 1 // consume opening quote
        var result = ""
        while i < c.count {
            let ch = c[i]
            if ch == "\"" { i += 1; return result }
            if ch == "\\" {
                i += 1
                guard i < c.count else { throw ParseError("bad escape") }
                switch c[i] {
                case "\"": result.append("\""); i += 1
                case "\\": result.append("\\"); i += 1
                case "/": result.append("/"); i += 1
                case "b": result.append("\u{08}"); i += 1
                case "f": result.append("\u{0C}"); i += 1
                case "n": result.append("\n"); i += 1
                case "r": result.append("\r"); i += 1
                case "t": result.append("\t"); i += 1
                case "u":
                    i += 1
                    guard i + 4 <= c.count else { throw ParseError("bad \\u escape") }
                    let hex = String(c[i..<i+4])
                    guard let code = UInt32(hex, radix: 16) else {
                        throw ParseError("bad \\u escape \(hex)")
                    }
                    guard let scalar = Unicode.Scalar(code) else {
                        throw ParseError("bad \\u escape \(hex)")
                    }
                    result.append(Character(scalar))
                    i += 4
                default:
                    throw ParseError("bad escape \(c[i])")
                }
            } else {
                result.append(ch)
                i += 1
            }
        }
        throw ParseError("unterminated string")
    }

    private static func parseNumber(_ c: [Character], _ i: inout Int) throws -> Value {
        let start = i
        if i < c.count, c[i] == "-" { i += 1 }
        while i < c.count, c[i].isNumber { i += 1 }
        var isFloat = false
        if i < c.count, c[i] == "." {
            isFloat = true
            i += 1
            while i < c.count, c[i].isNumber { i += 1 }
        }
        if i < c.count, c[i] == "e" || c[i] == "E" {
            isFloat = true
            i += 1
            if i < c.count, c[i] == "+" || c[i] == "-" { i += 1 }
            while i < c.count, c[i].isNumber { i += 1 }
        }
        let text = String(c[start..<i])
        if !isFloat, let int = Int64(text) {
            return .int(int)
        }
        guard let float = Double(text) else {
            throw ParseError("bad number \(text)")
        }
        return .float(float)
    }
}
