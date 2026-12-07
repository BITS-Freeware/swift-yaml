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
    } catch { print("  ERROR(parser): " + String(describing: error)) }
    print()
}
