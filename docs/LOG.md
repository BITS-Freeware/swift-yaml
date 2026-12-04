# Log

Older status log lines, moved out of `STATUS.md` to keep it short. Newest
first.

- 2026-12-04: M2 — added the event parser (`Parser.swift`), moved the event
  model into the library, added block-collection/`key` scanner tokens and
  spec-6.5.1 tag handles (decision 0002); added `Tools/Probe`. Conformance
  95 → 249/402; synced `expected-failures.txt` (153 entries); all unit tests
  green; `check.sh` green. Pushed `1a4a471`.
- 2026-12-04: M1 — extended `ScannerSpecExamples` to all ch. 5–8 examples
  (72 tests) via `Tools/SpecDump`; fixed scalar line folding + unknown
  directives (spec 6.13). 130 tests pass; conformance 95/402.
- 2026-12-03: M1 — added `ScannerSpecExamples.swift` (spec examples 5.3–5.12).
- 2026-12-03: M1 — restored the WIP scanner, fixed its compile errors, added
  57 scanner unit tests; fixed 4 scanner bugs (streamStart, tag-handle split,
  block-scalar blank lines, keep chomping). 68 tests pass; conformance 95/402.
- 2026-12-03: M0 — vendored suite (402 cases) + `SOURCE.md`; event model +
  `test.event` parser/renderer; conformance harness with
  `expected-failures.txt` (307 entries); `scripts/check.sh`; CI workflow;
  `.gitignore`. Starting pass count 95/402.
- 2026-12-03: CI red on `4db929f` — `ubuntu-latest` is now 26.04, unsupported
  by `setup-swift@v2`. Pinned the Linux leg to `ubuntu-24.04` (decision 0001);
  pushed `68924a7`.
- 2026-12-03: repository set up with README, AGENTS, ROADMAP and STATUS.
