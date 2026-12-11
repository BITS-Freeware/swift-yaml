// swift-yaml benchmark: parse, compose and emit a large generated document.
//
// Usage: swift run Benchmark [megabytes]
//   megabytes  target size of the generated document (default 10)
//
// Prints the wall-clock time of each phase and the document size. The
// numbers are recorded in docs/PERF.md.

import Foundation
import YAML

func generateDocument(targetBytes: Int) -> String {
    // Build a top-level mapping with a fixed set of keys. Each key maps to
    // a nested mapping of scalar leaves, so the document is a realistic mix
    // of structure and plain scalars. We repeat the pattern until the
    // serialized size reaches the target.
    var out = ""
    var i = 0
    while out.utf8.count < targetBytes {
        out += "section_\(i):"
        out += "\n  name: \"value_\(i)\""
        out += "\n  count: \(i)"
        out += "\n  ratio: \(Double(i) / 7.0)"
        out += "\n  enabled: \(i % 2 == 0)"
        out += "\n  tags:"
        out += "\n    - tag_\(i)_0"
        out += "\n    - tag_\(i)_1"
        out += "\n    - tag_\(i)_2"
        out += "\n"
        i += 1
    }
    return out
}

/// Run `body`, print its wall-clock time, and return its result.
func timed<T>(_ label: String, _ body: () throws -> T) rethrows -> T {
    let start = DispatchTime.now()
    let result = try body()
    let end = DispatchTime.now()
    let seconds = Double(end.uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000_000
    print(String(format: "%@: %.3f s", label, seconds))
    return result
}

let megabytes = CommandLine.arguments.count > 1
    ? (Int(CommandLine.arguments[1]) ?? 10)
    : 10
let targetBytes = megabytes * 1_000_000

let input = generateDocument(targetBytes: targetBytes)
let sizeMB = Double(input.utf8.count) / 1_000_000
print(String(format: "document: %.2f MB (%d bytes)", sizeMB, input.utf8.count))

// Parse: scan the source into tokens and parse them into events.
let events = try timed("parse") {
    let tokens = try Scanner(input).all()
    return try Parser(tokens).parse()
}

// Compose: turn the event stream into a Value.
let value = try timed("compose") {
    try Composer(events).composeSingle()
}

// Emit: serialize the event stream back to YAML text.
let emitted = try timed("emit") {
    try Emitter().emit(events)
}

// Sanity check: the emitted text must re-parse to the same value, so the
// benchmark exercises a real round trip.
let reparsed = try YAML.load(emitted)
guard reparsed == value else {
    print("benchmark: round-trip mismatch")
    exit(1)
}
print("round-trip: ok")
