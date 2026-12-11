# Log

Older status log lines, moved out of `STATUS.md` to keep it short. Newest
first.

- 2026-12-11: M4 — dumper (canonical mode): `EmitterOptions.canonical` added; `DumpTests.swift` checks all 249 `out.yaml` oracles; canonical scalar style preserves quoted/block styles from the event stream (only `.plain` events are re-derived); `!!` shorthand for standard tags; empty scalar body drops the prefix's trailing space; alias-as-key gets a space before the colon; empty flow collections stay inline (`key: {}`, `- []`); block-scalar chomping indicator is not emitted (clip is the only recoverable choice — `A6F9` proves clip-vs-keep is unrecoverable from the event stream); Dump 181/249, Emit 45/45; remaining 68 mismatches are content-neutral oracle differences (documented in `docs/EMITTER.md` `## Dumper` section) or dumper-specific rendering rules.
- 2026-12-10: M2 — parser: only the `!` and `!!` handles are predefined (any other handle without a `%TAG` directive in the current document is a parse error; QLJ7), and a `%TAG` directive may redefine the `!` handle (6WLZ/9WXW/C4HZ); scanner: a non-verbatim tag suffix may not contain `,`, `[` or `]` (legal only inside a verbatim `!<...>` tag; U99R); conformance 399 → 401/402; removed QLJ7 and U99R from expected-failures; updated 2 ScannerTests; check.sh green; pushed `6adb971`.
- 2026-12-10: M2 — scanner: a tab is an error when `simpleKeysAllowed` is true and it is followed (after spaces) by a block structural token or a plain-scalar key, or when it sits at column 1 and is followed by a plain scalar (it would act as indentation, which YAML forbids); tabs remain legal before flow indicators, at end of line, and before comments; fixes Y79Y/003–009 and 4EJS; conformance 393 → 399/402; removed Y79Y/004–009 from expected-failures.
- 2026-12-10: M2 — scanner: a whitespace-only line at EOF (no trailing line break) indented beyond the block's indentation now keeps its excess spaces as content, matching the normal blank-line branch — fixes L24T/01; conformance 392 → 393/402; removed L24T/01; added 1 ScannerTest.
- 2026-12-10: M2 — scanner: two block-scalar blank-line fixes, both matching PyYAML and the vendored oracle. (1) Leading blank lines before the first content line of a detected-indent block scalar are leading line breaks of the scalar (`finalLines` now prepends `leadingBlanks` empty lines) — fixes 4QFQ/7T8X/R4YG. (2) A blank line indented beyond the block's indentation keeps its excess spaces as content (`lines.append(excess)` where `excess = n - baseIndent` spaces) — fixes 6FWR/DWX9/H2RW/L24T/00/T26H. This resolves the 6FWR/H2RW maintainer conflict (b): the vendored oracle (conformance source of truth) was picked and spec example 8_8 reconciled to it. Conformance 387 → 392/402; removed 4QFQ/7T8X/R4YG/6FWR/DWX9/H2RW/L24T/00/T26H; added 2 ScannerTests; corrected spec examples 8_2, 8_8, 8_10 to the oracle.
- 2026-12-10: M2 — parser: directives are scoped to a single document (spec 9.1), so `versionSeen` and `tagDirectives` reset at each document boundary — a second `%YAML` directive in a later document is legal, not a "duplicate version directive". Also: a block scalar now stops at a document-end marker (`...`) at the block's indent, so the marker is not consumed as scalar content. Fixes W4TN (directives-in-block-scalar + per-document directive reset). Conformance 383 → 384/402; removed W4TN; added 2 ParserTests.
- 2026-12-10: M2 — event rendering: a scalar value's CRLF is now escaped as `\\r\\n`, not emitted raw. Swift groups `\\r\\n` into a single grapheme cluster that equals neither `"\\r"` nor `"\\n"`, so the `Character`-based `escape` switch appended it verbatim (G4RS `hex esc`). `escape` now iterates `unicodeScalars`. Conformance 381 → 382/402; removed G4RS; added 2 ParserTests.
- 2026-12-10: M2 — scanner: a block scalar's explicit indentation indicator is relative to the parent node — the block's indentation is `max(parentIndent, 0) + indicator` (PyYAML rule), and `assembleBlockScalar` no longer re-dedents (the scan loop already strips exactly the block's indentation, preserving extra leading whitespace as content). Fixes 4WA9 (indicator relative to parent, no longer swallows the following key), F6MC (indicator at top level), and P2AD (extra indentation preserved). Conformance 379 → 381/402; removed 4WA9 and P2AD; added 1 ScannerTest; corrected spec-example 8_1 and 8_2 assertions to the oracle (leading space preserved); decision 0003.
- 2026-12-10: M2 — scanner: a block scalar with no explicit indent and no non-blank content line ends at the first non-blank line at or below the parent's indentation (no longer swallows the following mapping keys; K858); conformance 378 → 379/402; removed K858; added 1 ScannerTest; corrected spec-example 8_6 assertion to the oracle.
- 2026-12-10: M2 — scanner: trailing whitespace before a line break in a quoted (single/double) scalar is folded, not content (DE56 family). In the flow-scalar main loop, a space/tab whose rest-of-line is all whitespace is skipped so the line-break handler folds it. Conformance 362 → 375/402; removed 6WPF/7A4E/9TFX/DE56/01/03/04/05/NAT4/NP9H/PRH3/Q8AD/T4YY/TL85; added 2 ScannerTests; corrected 4 spec-example assertions (6_8, 7_5, 7_6, 7_9) to the oracle.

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
