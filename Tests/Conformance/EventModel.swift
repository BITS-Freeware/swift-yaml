import Foundation

/// A single YAML event, matching the YAML 1.2.2 event model and the
/// yaml-test-suite `test.event` line format.
///
/// See `docs/decisions/0001-test-suite-layout.md` for the exact rendering
/// rules. The `test.event` oracle is produced by
/// `YAML::PP::Common::event_to_test_suite` with `{ flow => 1 }`.
public enum Event: Equatable, Sendable {
    case streamStart
    case streamEnd
    case documentStart(explicit: Bool)
    case documentEnd(explicit: Bool)
    case alias(anchor: String)
    case scalar(
        style: ScalarStyle,
        value: String,
        anchor: String?,
        tag: String?
    )
    case mappingStart(
        flow: Bool,
        anchor: String?,
        tag: String?
    )
    case mappingEnd
    case sequenceStart(
        flow: Bool,
        anchor: String?,
        tag: String?
    )
    case sequenceEnd
}

/// The five scalar styles, in the order the test suite renders them.
public enum ScalarStyle: Equatable, Sendable {
    case plain
    case singleQuoted
    case doubleQuoted
    case literal
    case folded

    /// The one-character style marker used in `test.event` lines.
    var marker: String {
        switch self {
        case .plain: return ":"
        case .singleQuoted: return "'"
        case .doubleQuoted: return "\""
        case .literal: return "|"
        case .folded: return ">"
        }
    }
}

// MARK: - Rendering to `test.event` lines

extension Event {
    /// Render this event to a single `test.event` line (no trailing newline).
    ///
    /// This must match the upstream generator exactly, byte for byte.
    public var line: String {
        switch self {
        case .streamStart:
            return "+STR"
        case .streamEnd:
            return "-STR"
        case .documentStart(let explicit):
            return explicit ? "+DOC ---" : "+DOC"
        case .documentEnd(let explicit):
            return explicit ? "-DOC ..." : "-DOC"
        case .alias(let anchor):
            return "=ALI *\(anchor)"
        case .scalar(let style, let value, let anchor, let tag):
            var s = "=VAL"
            s += properties(anchor: anchor, tag: tag)
            s += " " + style.marker + escape(value)
            return s
        case .mappingStart(let flow, let anchor, let tag):
            var s = "+MAP"
            if flow { s += " {}" }
            s += properties(anchor: anchor, tag: tag)
            return s
        case .mappingEnd:
            return "-MAP"
        case .sequenceStart(let flow, let anchor, let tag):
            var s = "+SEQ"
            if flow { s += " []" }
            s += properties(anchor: anchor, tag: tag)
            return s
        case .sequenceEnd:
            return "-SEQ"
        }
    }

    private func properties(anchor: String?, tag: String?) -> String {
        var s = ""
        if let anchor { s += " &\(anchor)" }
        if let tag { s += " <\(tag)>" }
        return s
    }

    /// Escape a scalar value the way the upstream generator does:
    /// backslash, tab, CR, LF and backspace become two-character escapes;
    /// everything else is verbatim.
    private func escape(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.count)
        for ch in value {
            switch ch {
            case "\\": out += "\\\\"
            case "\t": out += "\\t"
            case "\r": out += "\\r"
            case "\n": out += "\\n"
            case "\u{08}": out += "\\b"
            default: out.append(ch)
            }
        }
        return out
    }
}

/// Render a full event stream to `test.event` text (one event per line,
/// trailing newline).
public func renderEvents(_ events: [Event]) -> String {
    events.map { $0.line }.joined(separator: "\n") + (events.isEmpty ? "" : "\n")
}
