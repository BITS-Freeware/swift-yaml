import Foundation
@testable import YAML

/// Parse `test.event` text (one event per line) back into events.
///
/// The inverse of `Event.line`. Used to load the oracle and to detect
/// "a listed case started passing".
public enum EventParser {
    public static func parse(_ text: String) throws -> [Event] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var events: [Event] = []
        for (index, raw) in lines.enumerated() {
            var line = String(raw)
            if line.hasSuffix("\r") { line = String(line.dropLast()) }
            if line.isEmpty { continue }
            guard let event = parseLine(line) else {
                throw Error.badLine(line: line, at: index + 1)
            }
            events.append(event)
        }
        return events
    }

    public static func parseLine(_ line: String) -> Event? {
        if line == "+STR" { return .streamStart }
        if line == "-STR" { return .streamEnd }
        if line == "+DOC" { return .documentStart(explicit: false) }
        if line == "+DOC ---" { return .documentStart(explicit: true) }
        if line == "-DOC" { return .documentEnd(explicit: false) }
        if line == "-DOC ..." { return .documentEnd(explicit: true) }
        if line == "-MAP" { return .mappingEnd }
        if line == "-SEQ" { return .sequenceEnd }

        if line.hasPrefix("+MAP") {
            return collectionStart(line, base: "+MAP", flowMarker: " {}")
        }
        if line.hasPrefix("+SEQ") {
            return collectionStart(line, base: "+SEQ", flowMarker: " []")
        }
        if line.hasPrefix("=ALI *") {
            return .alias(anchor: String(line.dropFirst(6)))
        }
        if line.hasPrefix("=VAL") {
            return scalar(line)
        }
        return nil
    }

    /// `+MAP [{}] [&anchor] [<tag>]`
    private static func collectionStart(
        _ line: String,
        base: String,
        flowMarker: String
    ) -> Event? {
        var rest = line.dropFirst(base.count)
        var flow = false
        if rest.hasPrefix(flowMarker) {
            flow = true
            rest = rest.dropFirst(flowMarker.count)
        }
        let (anchor, tag, remainder) = parseProperties(rest)
        guard remainder.isEmpty else { return nil }
        if base == "+MAP" {
            return .mappingStart(flow: flow, anchor: anchor, tag: tag)
        }
        return .sequenceStart(flow: flow, anchor: anchor, tag: tag)
    }

    /// `=VAL [&anchor] [<tag>] <style><escaped content>`
    private static func scalar(_ line: String) -> Event? {
        var rest = line.dropFirst(4) // "=VAL"
        let (anchor, tag, remainder) = parseProperties(rest)
        guard remainder.hasPrefix(" ") else { return nil }
        rest = remainder.dropFirst()
        guard let first = rest.first,
              let style = ScalarStyle(markers: [first]) else {
            return nil
        }
        let value = unescape(String(rest.dropFirst()))
        return .scalar(style: style, value: value, anchor: anchor, tag: tag)
    }

    /// Parse optional ` &anchor` then optional ` <tag>` from the front of
    /// `rest`. Returns the values and the unconsumed remainder.
    private static func parseProperties(
        _ rest: Substring
    ) -> (anchor: String?, tag: String?, remainder: Substring) {
        var anchor: String?
        var tag: String?
        var s = rest

        if s.hasPrefix(" &") {
            // Anchor name runs from just after " &" to the next space (or
            // the end of the string).
            let nameStart = s.index(s.startIndex, offsetBy: 2)
            let nameEnd: String.Index
            if let si = s[nameStart...].firstIndex(of: " ") {
                nameEnd = si
            } else {
                nameEnd = s.endIndex
            }
            anchor = String(s[nameStart..<nameEnd])
            s = nameEnd < s.endIndex ? s[nameEnd...] : ""
        }

        if s.hasPrefix(" <") {
            guard let close = s.firstIndex(of: ">") else {
                return (anchor, tag, s)
            }
            let tagStart = s.index(s.startIndex, offsetBy: 2)
            tag = String(s[tagStart..<close])
            s = s[s.index(after: close)...]
        }

        return (anchor, tag, s)
    }

    /// Reverse of `Event.escape`: `\\` `\t` `\r` `\n` `\b` back to the
    /// original characters; everything else verbatim.
    private static func unescape(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        var it = s.makeIterator()
        while let ch = it.next() {
            if ch == "\\" {
                switch it.next() {
                case "\\": out.append("\\")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "n": out.append("\n")
                case "b": out.append("\u{08}")
                case nil: out.append("\\")
                default: out.append("\\")
                }
            } else {
                out.append(ch)
            }
        }
        return out
    }

    public enum Error: Swift.Error, CustomStringConvertible {
        case badLine(line: String, at: Int)
        public var description: String {
            switch self {
            case .badLine(let line, let at):
                return "unparseable test.event line \(at): \(line)"
            }
        }
    }
}

extension ScalarStyle {
    init?(markers: [Character]) {
        guard let m = markers.first else { return nil }
        switch m {
        case ":": self = .plain
        case "'": self = .singleQuoted
        case "\"": self = .doubleQuoted
        case "|": self = .literal
        case ">": self = .folded
        default: return nil
        }
    }
}
