# Status

- **Current milestone:** M2 (parser: tokens → events)
- **Last done:** flow-mapping keys that are bare scalars or collections are
  now accepted (stale simple-key rejection still applies). Conformance
  254 → **257 of 402** (8KB6, 9BXH, SBG9 now pass; all removed from
  `expected-failures.txt`). All unit tests green; `scripts/check.sh`
  green. Pushed `1992293`.
- **Next step:** M2 — work the 149 remaining conformance failures by category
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

- 2026-12-04: M2 — flow-mapping keys bare scalars/collections accepted;
  fixed 8KB6, 9BXH, SBG9. Conformance 254 → 257/402; synced
  `expected-failures.txt` (149 entries); all unit tests green; `check.sh`
  green. Pushed `1992293`.
- 2026-12-04: M2 — scanner drops plain-scalar trailing line breaks (before a
  dedented line, comment, or EOF); fixed 5 conformance cases (4CQQ, J7VC,
  JHB9, M5DY, P94K) and corrected the spec-6.11 unit test (input identical to
  P94K). Conformance 249 → 254/402; synced `expected-failures.txt` (148
  entries); all unit tests green; `check.sh` green. Pushed `97e0a83`.
- Older entries: see `docs/LOG.md`.
