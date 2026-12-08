# Status

- **Current milestone:** M2 (parser: tokens → events)
- **Last done (2026-12-08):** Parser: allow document end without an open document (QT73/HWV9/M7A3). Conformance 333 → 336/402; removed QT73, HWV9, M7A3.
- **Last done (2026-12-08):** Parser: decode %XX percent escapes in tag suffixes (6CK3). Conformance 332 → 333/402; removed 6CK3.
- **Last done (2026-12-08):** Scanner: preserve leading blank lines in a folded block scalar's content (F6MC). Conformance 321 → 331 → 332/402; removed 9DXL, DK95/07, MUS6/02-06, PUW8, 6XDY, 6ZKB, F6MC.
- **Last done (2026-12-08):** Parser: empty explicit document now emits an empty plain-scalar root (was: docStart then docEnd with no root). Conformance 321 → 331/402; removed entries 9DXL, DK95/07, MUS6/02-06, PUW8, 6XDY, 6ZKB. Earlier narrow blank-line fix reverted (regressed spec 8_8).

- **Last done:** (2026-12-08) Parser: reject anchor/tag attached to an alias (SR86/SU74). Conformance 319 → 321/402; expected-failures.txt shrunk by 2.
- **Last done:** (2026-12-08) Parser: reject missing comma in flow mapping (T833). Conformance 318 → 319/402; expected-failures.txt shrunk by 1.
- **Last done:** (2026-12-08) Scanner: reject a block mapping whose first key is on the `---` line (9KBC/CXX2). Conformance 316 → 318/402; expected-failures.txt shrunk by 2.
- **Last done:** (2026-12-07) Parser: reject missing comma in flow sequence (CML9). Conformance 316/402; expected-failures.txt shrunk by 1.
- **Last done:** (2026-12-07) Scanner: stale flow-level simple keys preserved across line breaks; rejected at `case ":"` else-branch when they don't share the current line. DK4H and ZXT5 reject; conformance 315/402; expected-failures.txt shrunk by 2.
- **Last done:** (2026-12-07) Parser: %TAG directives scoped to the whole stream (not per document); conformance 312/402; pushed `06323ac`; scanner rejects content on block-scalar header line (S4GJ now rejects); pushed `8c71dbf`.
- **Last done:** (2026-12-07) Scanner: tab in indentation region in folded quoted scalars rejected only when no blank line separated the content lines (DK95/01 rejects; 7A4E/7.6/7.9/DK95/02/08/3RLN/4ZYM/5GBF parse; fold branch tracks sawBlankLine across folds). Conformance 313/402; expected-failures.txt shrunk by 1 (DK95/01 entry removed). check.sh green.
- **Last done (prior):** (2026-12-06) Scanner rejects comment without whitespace after block scalar indicator; conformance 306/402; expected-failures.txt synced (X4QW fixed); committed `3a9900b`.
- **Earlier:** (2026-12-06) Reverted trailing flow-entry separator rejection (regression on 5KJE/UDR7); restored `expected-failures.txt` to include 9JBA/CTN5/CVW2; conformance 302/402; check.sh green; committed `e788c3d`.
- **Earlier:** (2026-12-06) Parser: reject a document with more than one root node (BS4K/C2SP/KS4U). Conformance 299 → 302 of 402; expected-failures.txt shrunk by 3; check.sh green; committed `82a7a12`.
- **Older:** (2026-12-06) Scanner: quoted scalars terminated by a document indicator now reject (5TRB, 9MQT/01, RXY3). Conformance 296 → 299 of 402; expected-failures.txt shrunk by 3; check.sh green; committed `8fed087`.
- **Older:** (2026-12-05) Parser: pre-consumed anchor/tag passed into parseNode via preAnchor/preTag params; empty anchor/tag entries in block sequences emit an empty plain scalar (FH7J/PW8X/57H4/W42U/6PBE/S3PD/SKE5/F2C7 fixed). Conformance 275 → 278 of 402; pushed `3f9b2dd`.
- **Next step:** M2 — work remaining failures: ~45 "expected failure but parsed" (must-fail cases the parser wrongly accepts), ~22 "rejected: unexpected token", ~63 "stream mismatch". Next target: remaining must-fail cases (scanner/parser must reject malformed docs).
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

- Resolve the quoted-fold double-space conflict: vendored suite (9TFX etc., 10 cases) expects `"foo\nbar\nbaz"` after a trailing space folds to a single space; §8 spec examples (6.8, 7.5, 7.6, 7.9) and scanner-spec tests expect the current `"foo \nbar\nbaz"` (trailing space kept). Attempt reverted 2026-12-08 (check.sh would have been red); the 10 stream-mismatch entries for these cases are still listed. Decision: pick the spec tests or the oracle.
- Resolve the block-scalar blank-line conflict — TWO conflict families now documented:
  (a) 4QFQ/7T8X: vendored oracle expects leading blank lines in `>`-block captured as content (7T8X expects value starting with `\n`); §8 spec example testSpecExample8_10 for the identical input expects no leading `\n`. Decision: §8 spec tests were kept; vendored cases stay listed.
  (b) 6FWR/H2RW/L24T/00 (via narrow whitespace-preservation fix): vendored oracle expects blank-line content beyond baseIndent preserved as spaces; spec example 8_8 (identical input) expects `"literal\n\n\ntext\n"` — the two contradict. Reverted to keep spec; 3 entries removed in the attempt were restored. Recommend picking the vendored oracle (conformance source of truth) and reconciling spec examples in a maintainer decision.

## Log
- 2026-12-08: M2 — scanner rejects block mapping whose first key is on the `---` line (9KBC/CXX2); conformance 316 → 318/402; check.sh green; pushed.
- 2026-12-07: M2 — stale flow-level simple key kept across line breaks; rejected at `:` else-branch; DK4H + ZXT5 reject; conformance 315/402; check.sh green.
- 2026-12-07: M2 — tab in indentation region in folded quoted scalars rejected only when no blank line separated the content lines; conformance 313/402; pushed; check.sh green.
- 2026-12-06: M2 — `%YAML` directive with comment not preceded by a blank rejects; conformance 311/402; pushed `463d3dd`.
- 2026-12-06: M2 — 3 must-fail cases now pass (CTN5/G5U8/YJV2); conformance 309/402; pushed `c035fc4`.
- 2026-12-06: M2 — scanner rejects comment without whitespace after block scalar indicator; conformance 306/402; pushed `3a9900b`.
- 2026-12-06: M2 — duplicate version directive rejected; conformance 306/402; pushed `b91e96b`.

- 2026-12-04: M2 — flow-mapping keys bare scalars/collections accepted;
  fixed 8KB6, 9BXH, SBG9. Conformance 254 → 257/402; synced
  `expected-failures.txt` (149 entries); all unit tests green; `check.sh`
  green. Pushed `1992293`.
- 2026-12-06: M2 — parser reset `tagDirectives` at document end; conformance 288 → 296/402; expected-failures.txt shrunk by 8; check.sh green; pushed `2296875`.
- 2026-12-06: M2 — scanner: quoted scalars terminated by a document indicator reject; conformance 296 → 299/402; expected-failures.txt shrunk by 3; check.sh green; pushed `8fed087`.
- 2026-12-05: M2 — parser anchor/tag pre-consumption fix; conformance 278/402; pushed `3f9b2dd`.
- 2026-12-04: M2 — scanner drops plain-scalar trailing line breaks (before a
  dedented line, comment, or EOF); fixed 5 conformance cases (4CQQ, J7VC,
  JHB9, M5DY, P94K) and corrected the spec-6.11 unit test (input identical to
  P94K). Conformance 249 → 254/402; synced `expected-failures.txt` (148
  entries); all unit tests green; `check.sh` green. Pushed `97e0a83`.
- Older entries: see `docs/LOG.md`.
- 2026-12-06: M2 — parser rejected multi-root documents; conformance 299 → 302/402; expected-failures.txt shrunk by 3; check.sh green; pushed `82a7a12`.
- 2026-12-06: M2 — reverted trailing flow-entry separator rejection; conformance back to 302/402; expected-failures.txt restored to 97 entries; check.sh green; committed `e788c3d`.

- 2026-12-08: M2 — attempted 4MUZ fix (allow stale flow-level simple key across line break in `:` handler); fixed 4MUZ/00, 4MUZ/02, 9SA2 but regressed DK4H (must-reject became parse). Reverted (`git checkout`); conformance back to 336/402; tree clean. DK4H vs 4MUZ-family need a maintainer call on the flow-key-across-line-break rule.
