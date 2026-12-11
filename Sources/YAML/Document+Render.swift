import Foundation

/// Rendering of `Value` trees to YAML text, used when an edited
/// subtree must be re-emitted.
extension Document {
    /// Render a value as YAML text.
    static func render(value: Value) throws -> String {
        switch value {
        case .string(let s):
            return Self.renderScalar(s)
        case .int(let i):
            return String(i)
        case .float(let f):
            return Self.renderFloat(f)
        case .bool(let b):
            return b ? "true" : "false"
        case .null:
            return "null"
        case .sequence(let elements):
            var lines: [String] = []
            for element in elements {
                let rendered = try render(value: element)
                lines.append("- " + rendered)
            }
            return lines.joined(separator: "\n")
        case .mapping(let entries):
            var lines: [String] = []
            for entry in entries {
                let keyText = Self.renderKey(entry.key)
                let valueText = try render(value: entry.value)
                lines.append(keyText + ": " + valueText)
            }
            return lines.joined(separator: "\n")
        }
    }

    /// Render a key as YAML text.
    private static func renderKey(_ key: Value) -> String {
        switch key {
        case .string(let s):
            return Self.renderScalar(s)
        case .int(let i):
            return String(i)
        case .float(let f):
            return Self.renderFloat(f)
        case .bool(let b):
            return b ? "true" : "false"
        case .null:
            return "null"
        default:
            return "null"
        }
    }

    /// Render a scalar string, quoting if needed.
    private static func renderScalar(_ s: String) -> String {
        if s.isEmpty {
            return "''"
        }
        let needsQuotes = s.hasPrefix("#") || s.hasPrefix("&") || s.hasPrefix("*")
            || s.hasPrefix("!") || s.hasPrefix("|") || s.hasPrefix(">")
            || s.hasPrefix("%") || s.hasPrefix("@") || s.hasPrefix("`")
            || s.hasPrefix("- ") || s.hasPrefix("? ") || s.hasPrefix(": ")
            || s.contains(": ") || s.contains(" #")
            || s.hasSuffix(":") || s.hasPrefix("\"") || s.hasPrefix("'")
            || s.contains("\n") || s.contains("\t")
            || s == "true" || s == "false" || s == "null" || s == "~"
            || s == "yes" || s == "no" || s == "on" || s == "off"
            || Int64(s) != nil || Double(s) != nil
        if needsQuotes {
            return "\"" + s.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\t", with: "\\t") + "\""
        }
        return s
    }

    /// Render a float.
    private static func renderFloat(_ f: Double) -> String {
        if f.isInfinite {
            return f > 0 ? ".inf" : "-.inf"
        }
        if f.isNaN {
            return ".nan"
        }
        if f == f.rounded() && abs(f) < 1e15 {
            return String(Int64(f))
        }
        return String(f)
    }

    /// Render a key-value entry as YAML text.
    static func renderEntry(key: String, value: Value) throws -> String {
        let keyText = Self.renderScalar(key)
        let valueText = try Self.render(value: value)
        return keyText + ": " + valueText
    }
}
