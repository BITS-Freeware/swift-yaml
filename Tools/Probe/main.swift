import Foundation
import YAML

let rawArgs = Array(CommandLine.arguments.dropFirst())
let args = rawArgs.first == "--" ? Array(rawArgs.dropFirst()) : rawArgs
for input in args {
    print("=== INPUT: " + input.debugDescription + " ===")
    do {
        let s = try Scanner(input)
        for t in try s.all() {
            print("  " + String(describing: t))
        }
    } catch {
        print("  ERROR: " + String(describing: error))
    }
    print()
}
