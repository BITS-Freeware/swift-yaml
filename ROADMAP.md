# Roadmap

Goal: `swift-yaml` 0.1.0, a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, Linux) that parses and emits YAML exactly as the YAML 1.2.2 specification (yaml.org/spec/1.2.2) defines it, passes the whole YAML test suite, reports errors with line and column, and maps Swift types to and from YAML through `Codable`.

Fixed choices: Swift Package Manager only; one library product, `YAML`; no dependencies outside the Swift standard library and Foundation; MIT license; `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). The layers are separate and each is tested on its own: a scanner (tokens), a parser (events), a composer (a node graph with anchors, aliases and tags), a resolver (the YAML 1.2 Core schema, with the JSON and Failsafe schemas as options), and an emitter. Aliases are never expanded without limits: the composer has configurable limits on nesting depth, input size and the total number of nodes reached through aliases, so a "billion laughs" document fails fast with an error.

Oracles:
- The YAML test suite (github.com/yaml/yaml-test-suite, the `data` branch, MIT), vendored under `Tests/Conformance/yaml-test-suite/` with a `SOURCE.md` naming the upstream commit and license. Each case's `in.yaml` must produce exactly its `test.event` stream; cases marked `error` must fail; `in.json`, where present, must equal the composed value; `out.yaml` and `emit.yaml`, where present, are what the emitter must produce for that case's events.
- Every numbered example in the YAML 1.2.2 specification, written into tests with the example number in each test name (most are also in the suite; the tests name both).
- Round trips: for seeded random node graphs, `compose(emit(node)) == node` in every emitter style.

## M0: Skeleton and CI
Package `YAML`, `scripts/check.sh` (swift build, swift test), `.github/workflows/ci.yml` on `ubuntu-latest` and `macos-latest`, and the vendored suite with its `SOURCE.md`. A test harness that loads every case and runs it, writing the event stream in the suite's `test.event` format, and prints the number of passing cases. Cases expected to fail for now are listed in `Tests/Conformance/expected-failures.txt`, one case ID and reason per line, never skipped silently; the harness fails if a listed case starts passing, so the list only ever shrinks.
Done when: `scripts/check.sh` passes locally and on CI, and `STATUS.md` records the starting pass count.

## M1: Scanner
Characters and encodings (UTF-8, UTF-16 and UTF-32 with or without a byte order mark), line breaks, indentation, comments, directives (`%YAML`, `%TAG`), document markers, flow and block indicators, anchors, aliases, tags, and every scalar style: plain, single-quoted, double-quoted (every escape), literal and folded (with chomping and indentation indicators). Errors carry line, column and byte offset.
Done when: unit tests cover every token kind and every scalar style, including the specification's examples for chapters 5 to 8.

## M2: Parser (events)
Stream, document, sequence, mapping, scalar and alias events, block and flow collections, implicit and explicit keys, multiple documents, and directives scoped to their document.
Done when: every non-error case in the suite produces exactly its `test.event` stream, and every error case is rejected. `expected-failures.txt` is empty.

## M3: Composer and schemas
Nodes with tags, anchors and aliases (aliases share the anchored node), the alias limits from Fixed choices, and tag resolution with the Core schema (null, bool, int in decimal, octal `0o` and hexadecimal `0x`, float with `.inf` and `.nan`, str), plus the JSON and Failsafe schemas as options. `YAML.Value` keeps a mapping's key order and reports duplicate keys as an error.
Done when: every case with an `in.json` composes to that value, a test shows a billion-laughs document failing within the limits, and each schema's resolution table from the specification is covered by tests.

## M4: Emitter
Emit events or nodes in block style, flow style, or a mix chosen per collection, with options for indentation, line width, quoting preference, explicit document markers, and anchors for shared nodes. Strings that would resolve to another type, or that need it, are quoted.
Done when: every case with an `out.yaml` or `emit.yaml` emits it exactly (or is listed in `docs/EMITTER.md` with the reason the output differs but parses to the same events), and 1,000 seeded random node graphs round-trip in every style.

## M5: Codable
`YAMLEncoder` and `YAMLDecoder`: structs, enums, optionals, arrays, dictionaries, `Date` and `Data` strategies like Foundation's JSON coders, key strategies (including snake case), and errors that say where in the document the problem is.
Done when: unit tests cover each supported type and each error, and a nested model round-trips in every emitter style.

## M6: Configuration files
The common use is configuration: keep comments and formatting when a document is edited. `YAML.Document` parses with trivia (comments and blank lines) attached, allows replacing, adding and removing values by path, and writes back with everything else unchanged.
Done when: tests edit sample configuration files (written in the repository, with comments, anchors and several scalar styles) and the diff of the output touches only the edited values.

## M7: Performance
A benchmark (parse, compose and emit a 10 MB generated document; record the times in `docs/PERF.md`) with a quick mode in `scripts/check.sh`.
Done when: the benchmark runs in `scripts/check.sh` and `docs/PERF.md` records the numbers.

## M8: Documentation and 0.1.0
README API guide with examples verified against the real API, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed with CI green and the full suite still passes. Then list "Move to BITS-Freeware" under Needs the Maintainer.
