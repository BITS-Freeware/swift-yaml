# M4: Emitter design

## Context

M4 (ROADMAP.md:28-30) requires emitting YAML in block, flow, or a mix chosen per
collection, with options for indentation, line width, quoting preference,
explicit document markers, and anchors for shared nodes. The Done-when is that
every case with an `out.yaml` or `emit.yaml` emits it exactly (or is listed in
`docs/EMITTER.md` with the reason the output differs but parses to the same
events), and 1,000 seeded random node graphs round-trip in every style.

The vendored suite carries two distinct oracles (SOURCE.md:19-20):

- `out.yaml` — the expected **dumper** output. The dumper re-derives a style
  for every value from the decoded content (a needs-test): plain when safe,
  single- or double-quoted when the content would otherwise resolve to another
  type or is not plain-safe, and a block scalar when the content is
  multi-line and block-friendly. Tag handles are expanded to long form.
- `emit.yaml` — the expected **emitter** output. The emitter preserves the
  input scalar style (plain, single, double, literal, folded) and each
  collection's flow flag, and emits document markers only when the event
  stream marks them explicit.

Of the 22 cases that carry both files, 21 differ; only `PRH3` is identical.
So one output cannot satisfy both oracles, and the library needs two
configurations of one emitter.

## Decision

Implement a single event-driven emitter, `Emitter`, that consumes `[Event]`
and writes YAML text. It is configured by `EmitterOptions`:

- `indent: Int` (default 2) — spaces per nesting level.
- `lineWidth: Int` (default 80) — soft wrap target for flow and quoted
  scalars.
- `explicitDocumentStart: Bool` / `explicitDocumentEnd: Bool` — force `---`
  / `...` regardless of the event's explicit flag.
- `canonical: Bool` (default false) — the dumper mode: re-derive every scalar
  style from content, expand tag handles to long form, and force explicit
  document markers. When false, the emitter preserves the input styles
  (the `emit.yaml` mode).

Two public entry points select the mode:

- `Emitter(events:options:)` — preserves input styles (emitter mode).
- `Emitter.dumper(events:)` — canonical mode (dumper mode).

The emitter re-encodes each scalar value in its chosen style:

- **plain** — verbatim, when the content is plain-safe and does not resolve
  to another type (dumper) or when the input was plain (emitter).
- **single-quoted** — newlines fold to spaces (a run of N newlines becomes
  N-1 literal newlines), `''` escapes a literal quote, and the value may span
  lines.
- **double-quoted** — emitted on a single line with `\n`, `\t`, `\"`, `\\`
  and other non-printable characters escaped.
- **literal `|`** / **folded `>`** — the content is indented by the current
  level; an explicit indentation indicator is added when the content's
  leading whitespace would be ambiguous (leading blank lines, or a first
  line whose leading spaces differ from the block indent).

Document markers: `---` is emitted iff the event is `documentStart(explicit:
true)` or `explicitDocumentStart` is set; `...` iff `documentEnd(explicit:
true)` or `explicitDocumentEnd` is set.

The emitter is a pure function of the event stream, so it cannot see the
input's leading whitespace. Eleven `emit.yaml` cases (6CA3, DK95/00, DK95/03,
DK95/04, DK95/05, DK95/07, DK95/08, L24T/00, L24T/01) carry an implicit `+DOC`
event yet a `---` marker in the oracle. Each was verified to parse to the same
events with the `---` removed, so the marker is content-neutral; these cases
are listed in `docs/EMITTER.md` with that reason rather than special-cased.

## Consequences

- The emitter is a pure function of the event stream plus options, so it is
  trivially testable against the 55 `emit.yaml` and 249 `out.yaml` oracles.
- The dumper's per-value style choice is a needs-test that must match the
  suite's dumper exactly; where it cannot, the case is listed in
  `docs/EMITTER.md` with the reason.
- Round-tripping (1,000 seeded graphs) is verified by emitting in each style
  and re-parsing to the same events.
