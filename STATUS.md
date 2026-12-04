# Status

- **Current milestone:** M1 (scanner)
- **Last done:** extended `ScannerSpecExamples` to all spec examples for
  chapters 5–8 (72 tests, each named after its example number, asserting the
  full token stream against the vendored test-suite oracle). Fixed the
  scanner bugs those tests exposed: plain/flow/block scalar line folding,
  and unknown/reserved directives are now ignored with a warning (spec
  6.13) instead of an error. Added `Tools/SpecDump`, a generator that
  re-emits the oracle tests from the suite. All 130 tests pass.
- **Next step:** M1 — verify the scanner against the full conformance suite
  (event-level), then move to M2 (parser: events).
- **Blocked on:** nothing.

## Starting pass count (M0 baseline)

- 402 cases total (333 single + 69 multi-case subdirs).
- **95 of 402 passing** with the M0 stub parser: 94 `error` cases (the stub
  rejects them, as required) + `AVM7` (empty document → `+STR`/`-STR`).
- The other 307 non-error, non-empty cases are listed in
  `Tests/Conformance/expected-failures.txt` (reason: "M0 stub: parser not
  implemented"). The harness fails if a listed case starts passing or if an
  unlisted case fails, so the list only ever shrinks.

## Notes

- The vendored suite has two symlink index dirs, `name/` (by case name) and
  `tags/` (by tag); the harness skips both. Real cases are the top-level
  4-character ID dirs.
- `scripts/check.sh` runs `swift build` + `swift test` (exactly what CI runs).
- CI: `.github/workflows/ci.yml` on `ubuntu-24.04` + `macos-latest`.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-03: repository set up with README, AGENTS, ROADMAP and STATUS.
- 2026-12-03: CI red on `4db929f` — `ubuntu-latest` is now 26.04, unsupported
  by `setup-swift@v2`. Pinned the Linux leg to `ubuntu-24.04` (decision 0001);
  pushed `68924a7`.
- 2026-12-03: M0 — vendored suite (402 cases) + `SOURCE.md`; event model +
  `test.event` parser/renderer; conformance harness with
  `expected-failures.txt` (307 entries); `scripts/check.sh`; CI workflow;
  `.gitignore`. Starting pass count 95/402.
- 2026-12-03: M1 — restored the WIP scanner, fixed its compile errors (cross-file
  state widened to `internal`; Reader UTF-16/UTF-32 decoding), then added 57
  scanner unit tests (every token kind + every scalar style, spec examples
  ch. 5–8). Tests exposed and fixed 4 scanner bugs: `streamStart` not emitted
  for empty/whitespace streams, tag-handle split dropped the leading `!`,
  block scalars dropped blank lines, and keep chomping lost trailing newlines.
  All 57 pass; conformance still 95/402.
- 2026-12-03: M1 — added `ScannerSpecExamples.swift` (8 tests, spec examples
  5.3–5.12, full token-stream assertions); removed temp probe/dump files.
  68 tests pass; conformance still 95/402.
- 2026-12-04: M1 — extended `ScannerSpecExamples` to all ch. 5–8 spec
  examples (72 tests) via the new `Tools/SpecDump` generator; fixed plain/flow/
  block scalar line folding and made unknown directives a warning (spec 6.13).
  130 tests pass; conformance still 95/402.
