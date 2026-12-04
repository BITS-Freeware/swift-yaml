# Status

- **Current milestone:** M2 (parser: tokens → events)
- **Last done:** added the M2 event parser (`Sources/YAML/Parser.swift`) and
  moved the event model into the library (`Sources/YAML/Event.swift`). The
  scanner now emits explicit block-collection tokens and `key` tokens for
  block mappings, and tag handles include their terminating `!` (spec 6.5.1,
  decision 0002). Conformance rose 95 → **249 of 402**; `expected-failures.txt`
  synced to the 153 still-failing cases so the gate tracks progress. All unit
  tests (scanner + spec examples) pass; `scripts/check.sh` green.
- **Next step:** M2 — work the 153 remaining conformance failures by category
  (see report): "expected failure but parsed", "rejected: unexpected token",
  and "stream mismatch".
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
- 2026-12-03: M1 — restored the WIP scanner, fixed its compile errors, added
  57 scanner unit tests; fixed 4 scanner bugs (streamStart, tag-handle split,
  block-scalar blank lines, keep chomping). 68 tests pass; conformance 95/402.
- 2026-12-03: M1 — added `ScannerSpecExamples.swift` (spec examples 5.3–5.12).
- 2026-12-04: M1 — extended `ScannerSpecExamples` to all ch. 5–8 examples
  (72 tests) via `Tools/SpecDump`; fixed scalar line folding + unknown
  directives (spec 6.13). 130 tests pass; conformance 95/402.
- 2026-12-04: M2 — added the event parser (`Parser.swift`), moved the event
  model into the library, added block-collection/`key` scanner tokens and
  spec-6.5.1 tag handles (decision 0002); added `Tools/Probe`. Conformance
  95 → 249/402; synced `expected-failures.txt` (153 entries); all unit tests
  green; `check.sh` green. Pushed `1a4a471`.
