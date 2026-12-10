# 0003 — Block scalar explicit indentation indicator is relative to the parent

## Context

A block scalar header may carry an explicit indentation indicator (a digit
after `|` or `>`). The scanner previously treated it as an absolute column:
`baseIndent = max(explicit, firstContentLineIndent)`. That is wrong in two
ways.

1. **Absolute, not relative.** The indicator is relative to the parent node,
   not to column 0. For `- aaa: |2` the parent mapping sits at column 2, so
   the block's indentation is `2 + 2 = 4`, not `2`. Treating it as absolute
   made `|2` with content at column 4 use the content line's indentation and
   swallow the following key (case 4WA9).
2. **Re-dedenting in `assembleBlockScalar`.** After the scanning loop had
   already stripped exactly `baseIndent` characters from each content line,
   `assembleBlockScalar` computed a *common* leading indentation across the
   non-empty lines and stripped it again. For the no-explicit case that was a
   no-op (the loop had already removed the common indent), but for the
   explicit case it removed the *extra* indentation that the indicator
   requires to be preserved as content (e.g. `a: |2\n   xxx\n` must yield
   ` xxx\n`, not `xxx\n`).

PyYAML's `scan_block_scalar` (scanner.py) is the reference:
`min_indent = max(self.indent + 1, 1)`; when an increment (the indicator) is
present, `indent = min_indent + increment - 1`. In our terms, where the
parent's indentation is `indent` (which is `-1` at the top level), the block's
indentation is `max(parentIndent, 0) + explicitIndicator`.

## Decision

- The block's indentation with an explicit indicator is
  `baseIndent = max(parentIndent, 0) + explicitIndicator`, computed up front
  and never revised from the content lines.
- Without an explicit indicator the block's indentation is the first
  non-blank content line's indentation, which must exceed the parent's; a
  first non-blank line at or below the parent's indentation ends the (empty)
  block.
- The scanning loop strips exactly `baseIndent` characters from each content
  line, preserving any extra leading whitespace. `assembleBlockScalar` does
  **not** re-dedent; it uses the lines as produced.
- A content line indented below `baseIndent` ends the block (it is not part
  of the block). A line indented at or beyond `baseIndent` is content, with
  the extra indentation preserved.

## Consequences

- Cases 4WA9, F6MC, and P2AD now pass and are removed from
  `expected-failures.txt` (conformance 379 → 381 of 402).
- The spec-example assertions for 8.1 and 8.2 are corrected: the explicit
  indicator preserves the extra leading space as content (` folded\n`,
  ` strip`, ` explicit\n`), matching PyYAML.
- The `sawContentLine` flag is redundant with `indentDetected` and is
  removed.
- A separate, pre-existing bug remains (not fixed here): leading blank lines
  before the first content line of a block scalar are dropped instead of
  preserved as content (PyYAML keeps them). Tracked for a later fix.
