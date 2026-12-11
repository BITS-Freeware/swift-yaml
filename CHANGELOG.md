# Changelog

All notable changes to swift-yaml are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0] — 2026-12-11

First release. A dependency-free Swift library that parses and emits YAML
1.2.2, held to the public YAML test suite.

### Added

- **Scanner** — a byte-oriented scanner that produces a token stream for the
  full YAML 1.2.2 grammar: every scalar style (plain, single-quoted,
  double-quoted, literal and folded block scalars), flow and block
  collections, anchors, aliases, tags, directives, comments and multi-document
  streams. Rejects tabs in key positions, undeclared tag handles, and
  under-indented continuation lines of multi-line quoted scalars.
- **Parser** — turns the token stream into a stream of events, with error
  positions for every failure.
- **Composer** — composes events into `Value`s under the Core schema, with
  anchors and aliases and safe alias-expansion limits (`maxDepth`,
  `maxAliasNodes`).
- **Emitter** — an event-driven emitter with block-style output, preserving
  each scalar's style and each collection's flow or block form. Canonical mode
  restyles scalars that cannot round-trip (block scalars with tab issues,
  non-ASCII escaping, folded blank-line rules, and more).
- **`YAML.load` / `YAML.loadAll`** — top-level entry points that parse a
  document (or stream) into `Value`s.
- **`Value`** — the parsed value type (`.string`, `.int`, `.float`, `.bool`,
  `.null`, `.sequence`, `.mapping`) with `mappingEntries`, `sequenceElements`,
  `isMapping`, `isSequence` and a short human-readable `description`.
- **`YAMLDecoder` / `YAMLEncoder`** — `Codable` support mirroring
  `JSONDecoder` / `JSONEncoder`, with the usual key, date, data and float
  strategies. The encoder also takes `EmitterOptions`.
- **`YAML.Document`** — comment-preserving edits for configuration files.
  `replace(at:with:)`, `add(at:key:value:)` and `remove(at:)` address values by
  a path of mapping keys and splice the source on byte spans, so comments,
  blank lines, anchors, aliases, scalar styles and key order survive.
- **Benchmark** — a SwiftPM executable (`Tools/Benchmark`) that generates a
  document of a requested size and times parse, compose and emit, with a
  round-trip self-check. See `docs/PERF.md`.

### Fixed

- **O(n²) compose** — the composer's duplicate-key check was a linear scan of
  every key seen so far, making compose quadratic in the number of keys per
  mapping. `Value` and `MappingEntry` are now `Hashable`, and the check is an
  O(1) `Set` insert. Compose is now linear (10 MB: parse 3.790 s, compose
  0.610 s, emit 0.608 s).

### Conformance

- Held to the public YAML test suite: `in.yaml` (parse/compose) and `out.yaml`
  (emit) cases pass, with a small allowlist of content-neutral scalar-style
  discrepancies documented in `docs/`.

## [Unreleased]

### Added

- `scripts/check.sh` runs the benchmark in quick mode (`BENCH_MB`, default 1
  MB) after the tests.
- `docs/PERF.md` records the benchmark numbers and the compose fix.
