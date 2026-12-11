# 0004 — M3 composer, resolver, and `in.json` conformance

## Context

M2 (scanner + parser, tokens → events) is complete at 402/402 conformance. M3
adds the composer (events → a node graph with anchors, aliases, and tags), the
resolver (the YAML 1.2 Core schema, with the JSON and Failsafe schemas as
options), and a `YAML.Value` type that keeps a mapping's key order and reports
duplicate keys as an error. The milestone is held to the suite's `in.json`
oracles: 282 cases carry an `in.json`; 3 of those also carry an `error` marker
(DK95/01, DK95/06, 9MQT/01) and are scanner-level failures already handled by
M2, so 279 cases must compose and match their `in.json`.

## Decision

- **`YAML.Value`** is a public enum: `.string`, `.int(Int64)`,
  `.float(Double)`, `.bool`, `.null`, `.sequence([Value])`, and
  `.mapping([MappingEntry])`. A `MappingEntry` is a public struct with `key`
  and `value` fields; a mapping is an ordered array of entries (key order is
  preserved) and a duplicate key is a composition error. Integers are `Int64`.
  `Value` is `Equatable` (with a hand-written `==` so `Double.nan == .nan`)
  and deliberately not `Hashable`.
- **Resolver** (`Schema` = `.core`, `.json`, `.failsafe`) resolves an
  untagged scalar: Core applies the YAML 1.2.2 Core schema (null, bool, int in
  decimal / octal `0o` / hex `0x`, float with `.inf`/`.nan`, else str); JSON
  resolves only the JSON-compatible forms (null, true, false, decimal int,
  decimal float) and leaves everything else a string; Failsafe resolves every
  scalar to a string.
- **Scalar resolution precedence** (in the composer): (1) an explicit Core tag
  forces that type (`!!int "12"` is `12`); (2) any other explicit tag
  (private, verbatim, non-Core) forces a string, because the Core schema cannot
  resolve an unknown tag; (3) a non-plain scalar (quoted or block) with no tag
  is always a string, since implicit resolution applies only to plain scalars;
  (4) a plain scalar with no tag resolves implicitly against the schema.
- **Composer** turns the event stream into `Value`s. Anchors map to the node
  they name; an alias shares the anchored node (no copy); a re-anchored name
  overrides the earlier anchor for later aliases. Limits (from Fixed choices)
  are configurable: nesting depth and the total number of nodes reached through
  aliases. A "billion laughs" document fails fast with an error.
- **`in.json` conformance** is a new harness (`CompositionTests.swift`) in the
  ConformanceTests target, backed by a small dependency-free JSON parser
  (`JSONValue.swift`) that parses into the same `Value` type. There is no
  separate expected-failures file: every `in.json` case must match, and a case
  that fails is a hard failure.
- **Oracle comparison** happens at the boundary, not in the composer, so the
  library stays spec-correct. Two accommodations: (a) object key order is
  meaningless in JSON, so mappings are compared key-set-wise (the `RR7F`
  oracle lists keys in an order that contradicts its own `test.event`); (b)
  the oracle serializes whole-number floats as integers (`450.00` → `450`), so
  a whole-number float is treated as equal to its integer (`UGM3`).
- **Public entry point** is `YAML.load` (single document) and `YAML.loadAll`
  (stream), defaulting to `schema: .core, limits: .default`, built on the
  existing `Scanner` → `Parser` → `Composer` pipeline.

## Consequences

- A new `Value` type and four source files (`Value.swift`, `Resolver.swift`,
  `Composer.swift`, `YAML.swift`) plus the public `YAML` entry point.
- The suite's `in.json` oracles become the authority for M3, exactly as
  `test.event` is for M2.
- The composer's alias limits are the defense against billion-laughs; they are
  exercised by a dedicated unit test (an exponential bomb that composes within
  the limit and fails above it).
- The two oracle accommodations are recorded under "Needs the Maintainer" in
  `STATUS.md` as suite artifacts, not library bugs.
