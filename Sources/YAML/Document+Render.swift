import Foundation

/// Rendering of `Value` trees to YAML text, used when an edited
/// subtree must be re-emitted.
///
/// Rendering is indent-aware: a nested mapping or sequence is emitted on
/// its own lines, indented relative to the surrounding context, so that
/// adding or replacing a collection produces valid YAML.
extension Document {
    /// Render a value as YAML text, with `indent` as the base indentation
    /// for the value's own lines.
    static func render(value: Value, indent: String = "") throws -> String {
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
                switch element {
                case .mapping(let entries):
                    // A mapping item: first entry on the dash line, the
                    // rest aligned two columns in.
                    lines.append(try Self.renderMapping(
                        entries, firstPrefix: indent + "- ", indent: indent + "  "))
                case .sequence(let inner):
                    // A nested sequence: the dash is alone, items indented.
                    lines.append(indent + "-")
                    lines.append(try Self.render(value: .sequence(inner), indent: indent + "  "))
                default:
                    let rendered = try Self.render(value: element, indent: indent)
                    lines.append(indent + "- " + rendered)
                }
            }
            return lines.joined(separator: "\n")
        case .mapping(let entries):
            return try Self.renderMapping(entries, firstPrefix: indent, indent: indent)
        }
    }

    /// Render a mapping's entries. `firstPrefix` is prepended to the first
    /// entry's line (the base indent, or `- ` for a sequence item);
    /// `indent` is the indentation of continuation lines and of nested
    /// collections.
    private static func renderMapping(
        _ entries: [MappingEntry], firstPrefix: String, indent: String
    ) throws -> String {
        var lines: [String] = []
        for (i, entry) in entries.enumerated() {
            let keyText = Self.renderKey(entry.key)
            let prefix = (i == 0) ? firstPrefix : indent
            switch entry.value {
            case .mapping, .sequence:
                lines.append(prefix + keyText + ":")
                lines.append(try Self.render(value: entry.value, indent: indent + "  "))
            default:
                let valueText = try Self.render(value: entry.value, indent: indent)
                lines.append(prefix + keyText + ": " + valueText)
            }
        }
        return lines.joined(separator: "\n")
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

    /// Render a key-value entry as YAML text, with `indent` as the base
    /// indentation for the value's own lines (used when the value is a
    /// nested collection).
    static func renderEntry(key: String, value: Value, indent: String = "") throws -> String {
        let keyText = Self.renderScalar(key)
        switch value {
        case .mapping, .sequence:
            let valueText = try Self.render(value: value, indent: indent + "  ")
            return keyText + ":\n" + valueText
        default:
            let valueText = try Self.render(value: value, indent: indent)
            return keyText + ": " + valueText
        }
    }
}
