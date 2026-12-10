import Foundation

/// A single YAML event, matching the YAML 1.2.2 event model and the
/// yaml-test-suite `test.event` line format.
///
/// The parser (M2) turns a token stream into a sequence of these events.
/// The `test.event` oracle is produced by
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
    ///
    /// Iterates `unicodeScalars`, not `Character`s: Swift groups a CRLF
    /// (`\r\n`) into a single grapheme cluster that equals neither `"\r"`
    /// nor `"\n"`, so a `Character`-based switch would append it verbatim
    /// and leave the CR/LF unescaped.
    private func escape(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.unicodeScalars.count)
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x5C: out += "\\\\"
            case 0x09: out += "\\t"
            case 0x0D: out += "\\r"
            case 0x0A: out += "\\n"
            case 0x08: out += "\\b"
            default: out.unicodeScalars.append(scalar)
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
