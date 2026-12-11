import Foundation

/// The YAML 1.2 schemas a scalar can be resolved against.
public enum Schema: Equatable, Sendable {
    /// The YAML 1.2.2 Core schema: null, bool, int (decimal, octal `0o`,
    /// hex `0x`), float (with `.inf`/`.nan`), and str.
    case core
    /// The JSON schema: only the JSON-compatible forms resolve to non-string
    /// types; everything else is a string.
    case json
    /// The Failsafe schema: every scalar is a string.
    case failsafe
}

/// Resolves an untagged scalar string to a `Value` under a schema.
///
/// An explicit tag (handled by the composer) forces the type; this resolver
/// only applies to scalars with no tag.
enum Resolver {
    static func resolve(_ scalar: String, schema: Schema) -> Value {
        switch schema {
        case .failsafe:
            return .string(scalar)
        case .json:
            return resolveJSON(scalar)
        case .core:
            return resolveCore(scalar)
        }
    }

    // MARK: - Core schema

    private static func resolveCore(_ s: String) -> Value {
        // null
        if s == "~" || s == "null" || s == "Null" || s == "NULL" || s.isEmpty {
            return .null
        }
        // bool
        if s == "true" || s == "True" || s == "TRUE" {
            return .bool(true)
        }
        if s == "false" || s == "False" || s == "FALSE" {
            return .bool(false)
        }
        // float (checked before int: a float like "1.5" or ".inf" would
        // otherwise be misread; "1" has no "." so it falls through to int)
        if let f = coreFloat(s) {
            return .float(f)
        }
        // int
        if let i = coreInt(s) {
            return .int(i)
        }
        return .string(s)
    }

    // MARK: - JSON schema

    private static func resolveJSON(_ s: String) -> Value {
        if s == "null" {
            return .null
        }
        if s == "true" {
            return .bool(true)
        }
        if s == "false" {
            return .bool(false)
        }
        // JSON number: decimal int or float (no octal/hex, no .inf/.nan)
        if let i = Int64(s) {
            return .int(i)
        }
        if let f = jsonFloat(s) {
            return .float(f)
        }
        return .string(s)
    }

    // MARK: - Core int

    /// A Core-schema integer: decimal, octal `0o`, or hex `0x`.
    private static func coreInt(_ s: String) -> Int64? {
        let t = s
        // sign
        var body = t
        var sign = 1
        if let first = body.first, first == "-" || first == "+" {
            if first == "-" { sign = -1 }
            body = String(body.dropFirst())
        }
        // hex
        if body.hasPrefix("0x") || body.hasPrefix("0X") {
            let hex = String(body.dropFirst(2))
            guard !hex.isEmpty, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
            guard let v = Int64(hex, radix: 16) else { return nil }
            return sign == 1 ? v : -v
        }
        // octal (0o prefix)
        if body.hasPrefix("0o") || body.hasPrefix("0O") {
            let oct = String(body.dropFirst(2))
            guard !oct.isEmpty, oct.allSatisfy({ $0.isOctalDigit }) else { return nil }
            guard let v = Int64(oct, radix: 8) else { return nil }
            return sign == 1 ? v : -v
        }
        // decimal
        guard !body.isEmpty, body.allSatisfy({ $0.isNumber }) else { return nil }
        guard let v = Int64(body) else { return nil }
        return sign == 1 ? v : -v
    }

    // MARK: - Core float

    /// A Core-schema float, including `.inf`/`.nan`.
    private static func coreFloat(_ s: String) -> Double? {
        // .inf / .nan (with optional sign)
        var body = s
        var sign = 1.0
        if let first = body.first, first == "-" || first == "+" {
            if first == "-" { sign = -1.0 }
            body = String(body.dropFirst())
        }
        if body == ".inf" || body == ".Inf" || body == ".INF" {
            return sign * Double.infinity
        }
        if body == ".nan" || body == ".NaN" || body == ".NAN" {
            return .nan
        }
        // decimal float: must contain a "." or an exponent
        guard s.contains(".") || s.contains("e") || s.contains("E") else {
            return nil
        }
        // reject forms that are not valid floats (e.g. "1.2.3", "1e", ".")
        let pattern = #"^[-+]?(\.[0-9]+|[0-9]+\.?[0-9]*)([eE][-+]?[0-9]+)?$"#
        guard s.range(of: pattern, options: .regularExpression) != nil else {
            return nil
        }
        // "1." is a float; "1" is not (handled by int). Ensure a "." or
        // exponent is present (already checked) and the string parses.
        guard let f = Double(s) else { return nil }
        return f
    }

    // MARK: - JSON float

    /// A JSON-schema float: a decimal number with a "." or exponent.
    private static func jsonFloat(_ s: String) -> Double? {
        guard s.contains(".") || s.contains("e") || s.contains("E") else {
            return nil
        }
        let pattern = #"^[-+]?(\.[0-9]+|[0-9]+\.?[0-9]*)([eE][-+]?[0-9]+)?$"#
        guard s.range(of: pattern, options: .regularExpression) != nil else {
            return nil
        }
        guard let f = Double(s) else { return nil }
        return f
    }
}

private extension Character {
    var isOctalDigit: Bool {
        "01234567".contains(self)
    }
}
