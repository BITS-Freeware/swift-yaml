# M6: Configuration files — span-annotated `YAML.Document`

## Context

M6 requires `YAML.Document` to parse a configuration file with trivia
(comments and blank lines) attached, allow replacing, adding and removing
values by path, and write back with everything else unchanged. The Done
when line: tests edit sample configuration files (with comments, anchors
and several scalar styles) and the diff of the output touches only the
edited values.

The current pipeline cannot do this as-is:

- `Token` carries no source spans (only `.error` has line/column/byteOffset).
- `Scanner.skipToNextToken()` discards comments and blank lines entirely —
  they leave no trace in the token or event stream.
- `Event` has no positions, and its `line` property must stay byte-exact
  against the `test.event` oracle.
- `Value` is a plain immutable enum with no style or trivia.
- `ScannerTests` and `ScannerSpecExamples` compare full `[Token]` arrays
  with `==`, so `Token` cannot gain a span field without breaking them.

## Decision

Build `YAML.Document` on a **span-annotated node tree** over the raw
source text, without changing `Token`, `Event`, `Value`, or the oracle
path.

1. Add a `Mark` struct (byte offset, line, column) to the scanner.
2. Record a mark at the start of each token's content (before
   `skipToNextToken` advances past it) and at the end (after the token's
   last character is consumed). Expose the mark stream alongside the token
   stream via a new `Scanner.marked()` method; leave `all()` and `next()`
   unchanged so existing tests pass.
3. Build a `DocumentNode` tree (scalar / mapping / sequence) where each
   node carries a `Span` (start/end byte offsets) covering its full source
   text including internal trivia.
4. `Document` stores the original source string plus the root
   `DocumentNode`. To write back, walk the tree: an unchanged node emits
   `source[span]` verbatim; an edited node re-emits its value via the
   existing `Emitter`. Trivia between nodes (comments, blank lines,
   indentation) is copied verbatim from the source gaps.

This guarantees "diff touches only the edited values": unchanged nodes are
byte-identical to the source, and only the edited node's span is
replaced.

## Consequences

- `Token`, `Event`, `Value`, `Parser`, `Composer`, and the conformance
  oracle are untouched; M1–M5 tests stay green.
- A new `Scanner.marked()` method and a new `Document` type are added.
- Editing a nested node re-emits that node's subtree (its internal
  comments are lost), but everything outside the edited span is preserved.
  This matches the "replace values by path" semantics.
- The `Document` writer must re-emit edited values with the same
  indentation context as the original, so the diff is minimal.
