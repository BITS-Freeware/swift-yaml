# Log

Older status log lines, moved out of `STATUS.md` to keep it short. Newest
first.

- 2026-12-11: M4 — emitter: `Emitter.swift` emits the event stream as block-style YAML (document markers, mappings, sequences, plain/single/double-quoted scalars, literal/folded block scalars); the block-scalar indentation indicator is emitted when the value starts with a space, when the first non-blank line carries leading spaces, or when it starts with `#`; EmitTests checks all 55 `emit.yaml` oracles — 45 match exactly, the 10 content-neutral differences are listed in `docs/EMITTER.md` and skipped by the harness; check.sh green; pushed `03f6ad6`, `e684be2`, `49ba153`.
- 2026-12-10: M2 — parser: a bare `?` (explicit key indicator with no key and no value) in a flow mapping yields an empty key and an empty value (after a `key` token, if the next token is not a node start the key is an empty plain scalar; DFF7); conformance 361 → 362/402; removed DFF7; added 1 ParserTest; check.sh green.

- 2026-12-10: M2 — scanner: a flow collection (`[`/`{`) used as a mapping key registers a simple key at the outer flow level, and `needMoreTokens()` considers pending simple keys at all flow levels (LX3P, M2N8/01, Q9WF); conformance 355 → 358/402; removed LX3P/M2N8-01/Q9WF; added 1 ScannerTest; corrected spec-example 6_12 assertion to the oracle (Q9WF); check.sh green.
- 2026-12-10: M2 — scanner: in flow context a `:` at the start of a line (only blanks before it) is a value indicator even when not followed by a blank/break/flow-indicator (`{ "foo"\n  :bar }` → key `foo`, value `bar`; 5MUD/K3WX); conformance 353 → 355/402; removed 5MUD/K3WX; added 1 ScannerTest (58MP/DBG4 non-regression); check.sh green.
- 2026-12-10: M2 — scanner: in flow context a `:` immediately preceded by a closing quote or a flow indicator is a value indicator (a plain scalar cannot end with a quote; `"JSON like":adjacent` → key `"JSON like"`, value `adjacent`; 9MMW/5T43/C2DT); conformance 358 → 361/402; removed 9MMW/5T43/C2DT; added 1 ScannerTest (5T43 `::` non-regression); corrected spec-example 7_18 assertion to the oracle (C2DT); check.sh green.
- 2026-12-10: M2 — scanner: an anchor/alias name is a run of non-blank, non-break, non-flow-indicator characters (`:` and `?` are part of the name; 2SXE/W5VH/Y2GN); conformance 350 → 353/402; removed 2SXE/W5VH/Y2GN; added 1 ScannerTest; check.sh green; pushed `2e2c693`.
- 2026-12-09: M2 — scanner: a tab in the indentation region of a plain-scalar continuation line is foldable whitespace, not content (NB6Z/UV7Q/HS5T). Conformance 347 → 350/402; removed NB6Z/UV7Q/HS5T; added 1 ScannerTest; corrected spec-example 7_12 to the oracle.
- 2026-12-09: M2 — scanner: tag body stops at a flow indicator (`,` `]` `}`) in flow context, matching the plain-scalar rule (WZ62: `!!str,` was swallowing the comma into the suffix). Conformance 346 → 347/402; removed WZ62; added 3 ScannerTests; corrected spec-example 7_2 to the oracle.
- 2026-12-09: M2 — parser: accept anchor and tag in either order (the scanner emits them in source order, so `!!str &a` yields a tag token before the anchor; the spec allows both). Conformance 343 → 346/402; removed 9KAX, CUP7, HMQ5; added ParserTests (6 cases).
- 2026-12-08: M2 — scanner: allow stale simple keys across line breaks in flow mappings (track flow-kind stack; reject stale keys only in flow sequences). Conformance 336 → 343/402; removed 4MUZ/00/01/02, 9SA2, NJ66, UT92, VJP3/01.
- 2026-12-08: M2 — parser: decode %XX percent escapes in tag suffixes (6CK3). Conformance 332 → 333/402; removed 6CK3.
- 2026-12-08: M2 — scanner: preserve leading blank lines in a folded block scalar's content (F6MC). Conformance 321 → 331 → 332/402; removed 9DXL, DK95/07, MUS6/02-06, PUW8, 6XDY, 6ZKB, F6MC.
- 2026-12-08: M2 — parser: empty explicit document now emits an empty plain-scalar root (was: docStart then docEnd with no root). Conformance 321 → 331/402; removed entries 9DXL, DK95/07, MUS6/02-06, PUW8, 6XDY, 6ZKB. Earlier narrow blank-line fix reverted (regressed spec 8_8).
- 2026-12-08: M2 — parser: reject anchor/tag attached to an alias (SR86/SU74). Conformance 319 → 321/402; expected-failures.txt shrunk by 2.
- 2026-12-08: M2 — parser: reject missing comma in flow mapping (T833). Conformance 318 → 319/402; expected-failures.txt shrunk by 1.
- 2026-12-08: M2 — scanner: reject a block mapping whose first key is on the `---` line (9KBC/CXX2). Conformance 316 → 318/402; expected-failures.txt shrunk by 2.
- 2026-12-07: M2 — parser: reject missing comma in flow sequence (CML9). Conformance 316/402; expected-failures.txt shrunk by 1.
- 2026-12-07: M2 — scanner: stale flow-level simple keys preserved across line breaks; rejected at `case ":"` else-branch when they don't share the current line. DK4H and ZXT5 reject; conformance 315/402; expected-failures.txt shrunk by 2.
- 2026-12-07: M2 — parser: %TAG directives scoped to the whole stream (not per document); conformance 312/402; pushed `06323ac`; scanner rejects content on block-scalar header line (S4GJ now rejects); pushed `8c71dbf`.
- 2026-12-07: M2 — scanner: tab in indentation region in folded quoted scalars rejected only when no blank line separated the content lines (DK95/01 rejects; 7A4E/7.6/7.9/DK95/02/08/3RLN/4ZYM/5GBF parse; fold branch tracks sawBlankLine across folds). Conformance 313/402; expected-failures.txt shrunk by 1 (DK95/01 entry removed). check.sh green.
- 2026-12-06: M2 — scanner rejects comment without whitespace after block scalar indicator; conformance 306/402; expected-failures.txt synced (X4QW fixed); committed `3a9900b`.
- 2026-12-06: M2 — reverted trailing flow-entry separator rejection (regression on 5KJE/UDR7); restored `expected-failures.txt` to include 9JBA/CTN5/CVW2; conformance 302/402; check.sh green; committed `e788c3d`.
- 2026-12-06: M2 — parser: reject a document with more than one root node (BS4K/C2SP/KS4U). Conformance 299 → 302 of 402; expected-failures.txt shrunk by 3; check.sh green; committed `82a7a12`.
- 2026-12-06: M2 — scanner: quoted scalars terminated by a document indicator now reject (5TRB, 9MQT/01, RXY3). Conformance 296 → 299 of 402; expected-failures.txt shrunk by 3; check.sh green; committed `8fed087`.
- 2026-12-05: M2 — parser: pre-consumed anchor/tag passed into parseNode via preAnchor/preTag params; empty anchor/tag entries in block sequences emit an empty plain scalar (FH7J/PW8X/57H4/W42U/6PBE/S3PD/SKE5/F2C7 fixed). Conformance 275 → 278 of 402; pushed `3f9b2dd`.
- 2026-12-08: M2 — fixed 4MUZ fix properly: track flowKinds stack; stale keys
  allowed in flow mappings, rejected in flow sequences. Conformance 336 →
  343/402; removed 4MUZ/00/01/02, 9SA2, NJ66, UT92, VJP3/01.
- 2026-12-06: M2 — `%YAML` directive with comment not preceded by a blank
  rejects; conformance 311/402; pushed `463d3dd`.
- 2026-12-06: M2 — 3 must-fail cases now pass (CTN5/G5U8/YJV2); conformance
  309/402; pushed `c035fc4`.
- 2026-12-06: M2 — scanner rejects comment without whitespace after block
  scalar indicator; conformance 306/402; pushed `3a9900b`.
- 2026-12-06: M2 — duplicate version directive rejected; conformance 306/402;
  pushed `b91e96b`.
- 2026-12-06: M2 — parser rejected multi-root documents; conformance 299 →
  302/402; expected-failures.txt shrunk by 3; check.sh green; pushed `82a7a12`.
- 2026-12-06: M2 — reverted trailing flow-entry separator rejection; conformance
  back to 302/402; expected-failures.txt restored to 97 entries; check.sh green;
  committed `e788c3d`.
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
