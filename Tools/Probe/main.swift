import Foundation
import YAML

let rawArgs = Array(CommandLine.arguments.dropFirst())
let args = rawArgs.first == "--" ? Array(rawArgs.dropFirst()) : rawArgs
for arg in args {
    // accept file paths too
    var input = arg
    if FileManager.default.fileExists(atPath: input) {
        input = try! String(contentsOfFile: input, encoding: .utf8)
    }
    print("=== INPUT: " + input.debugDescription + " ===")
    do {
        let s = try Scanner(input)
        for t in try s.all() { print("  " + String(describing: t)) }
    } catch { print("  ERROR(scanner): " + String(describing: error)) }
    do {
        let s = try Scanner(input)
        let tokens = try s.all()
        let events = try Parser(tokens).parse()
        print("  events:")
        print("    " + renderEvents(events).replacingOccurrences(of: "\n", with: "\n    "))
        let values = try Composer(events).compose()
        print("  composed: " + values.map { describe($0) }.joined(separator: " | "))
    } catch { print("  ERROR(parser): " + String(describing: error)) }
    print()
}

/// A compact, human-readable rendering of a composed value, for the
/// Probe tool.
func describe(_ v: Value) -> String {
    switch v {
    case .string(let s): return "\"" + s.debugDescription + "\""
    case .int(let i): return String(i)
    case .float(let f): return "f(" + String(f) + ")"
    case .bool(let b): return b ? "true" : "false"
    case .null: return "~"
    case .sequence(let items): return "[" + items.map(describe).joined(separator: ", ") + "]"
    case .mapping(let entries):
        return "{" + entries.map { describe($0.key) + ": " + describe($0.value) }.joined(separator: ", ") + "}"
    }
}
