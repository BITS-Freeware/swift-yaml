# swift-yaml

YAML 1.2 for Swift: a parser and emitter that follows the YAML 1.2.2 specification, with anchors and aliases, every scalar style, multiple documents, error positions, and `Codable` support. No dependencies. Works on macOS, iOS and Linux.

Status: v0.1.0. See `ROADMAP.md`, `STATUS.md`, and `CHANGELOG.md`. License: MIT.

## Requirements

- Swift 6.0 (or the latest toolchain)
- macOS, iOS or Linux

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-yaml.git", from: "0.1.0")
],
targets: [
    .target(name: "MyTarget", dependencies: [.product(name: "YAML", package: "swift-yaml")])
]
```

## Parsing

`YAML.load` parses a single document into a `Value`. A stream with no documents, or whose first document is empty, returns `.null`.

```swift
import YAML

let value = try YAML.load("""
    name: my-app
    count: 3
    ratio: 0.5
    enabled: true
    """)

// Inspect the value.
value.description          // {"name": "my-app", "count": 3, "ratio": 0.5, "enabled": true}
value.isMapping            // true
value.mappingEntries?.count // 4
```

A `Value` is one of `.string`, `.int`, `.float`, `.bool`, `.null`, `.sequence` or `.mapping`. Use `mappingEntries` and `sequenceElements` to walk collections, and `description` for a short, human-readable form.

`YAML.loadAll` parses a stream and returns one `Value` per document:

```swift
let docs = try YAML.loadAll("a: 1\n---\nb: 2\n")
docs.count                 // 2
```

Both entry points take a `schema` (default `.core`) and `limits` (default `.default`), which bound alias expansion and nesting depth.

## Emitting

The low-level pipeline is `Scanner` → `Parser` → `Emitter`. The emitter turns a stream of events into a YAML document, preserving each scalar's style (plain, single-quoted, double-quoted, literal, folded) and each collection's flow or block form.

```swift
let tokens = try Scanner("name: my-app\ncount: 3\n").all()
let events = try Parser(tokens).parse()
let text = try Emitter().emit(events)
// name: my-app
// count: 3
```

`EmitterOptions` controls the output:

```swift
let options = EmitterOptions(explicitDocumentStart: true, indent: 4)
let text = try Emitter(options: options).emit(events)
// ---
// name: my-app
// count: 3
```

The options are `explicitDocumentStart`, `explicitDocumentEnd`, `indent` (default 2), `lineWidth` (default `nil`, no wrapping) and `canonical`.

## Codable

`YAMLDecoder` and `YAMLEncoder` decode and encode any `Decodable` or `Encodable` type, mirroring `JSONDecoder` and `JSONEncoder`:

```swift
struct Config: Decodable, Encodable {
    let name: String
    let count: Int
}

let config = try YAMLDecoder().decode(Config.self, from: "name: my-app\ncount: 3\n")
config.name   // "my-app"
config.count  // 3

let text = try YAMLEncoder().encode(config)
// name: my-app
// count: 3
```

Both take the usual strategies (`keyDecodingStrategy` / `keyEncodingStrategy`, `dateDecodingStrategy` / `dateEncodingStrategy`, `dataDecodingStrategy` / `dataEncodingStrategy`), and the encoder also takes `EmitterOptions`.

## Editing configuration files

`YAML.Document` parses a document and edits it in place, preserving the bytes it does not touch: comments, blank lines, anchors, aliases, scalar styles and key order all survive. Edits are addressed by a path of mapping keys.

```swift
var doc = try Document(source: """
    app:
      name: my-app
      retries: 3
    """)

try doc.replace(at: ["app", "retries"], with: .int(5))
try doc.add(at: ["app"], key: "timeout", value: .int(30))

print(doc.output)
// app:
//   name: my-app
//   retries: 5
//   timeout: 30
```

The edit methods are `replace(at:with:)`, `add(at:key:value:)` and `remove(at:)`. `remove` deletes the whole mapping entry, and a multi-line replacement (for example, replacing a scalar with a sequence) is indented to match the value's position.

## Performance

See `docs/PERF.md` for benchmark numbers and notes. The benchmark is a SwiftPM executable at `Tools/Benchmark`:

```sh
swift run Benchmark 10   # parse, compose and emit a 10 MB document
```

## License

MIT. See `LICENSE`.
