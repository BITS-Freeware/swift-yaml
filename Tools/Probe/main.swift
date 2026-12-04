import Foundation
import YAML

let args = Array(CommandLine.arguments.dropFirst())
for input in args {
    print("=== INPUT: \(input.debugDescription) ===")
    do {
        let s = try Scanner(input)
        for t in try s.all() {
            print("  \(t)")
        }
    } catch {
        print("  ERROR: \(error)")
    }
    print()
}
