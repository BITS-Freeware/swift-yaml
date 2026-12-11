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

1. Add a `Span` struct (start/end byte offsets) and a `TokenMark`
   (a `Span` plus a content flag) to the scanner. The scanner records a
   mark for each token it produces, kept in a `tokenMarks` array in
   lockstep with `tokens`. `Scanner.next()` drains the pending marks into
   a `consumedMarks` array, which is the single source of truth for
   consumers (a token's mark is the one consumed alongside it).
2. Build a `DocumentNode` tree (scalar / mapping / sequence) where each
   node carries a `Span` covering its source text. Scalar leaves resolve
   through the existing `Composer.resolveScalar(_:style:tag:schema:)`
   with the Core schema, so a `Document` value matches what the
   `Composer` would produce.
3. `Document` stores the original source string plus the root
   `DocumentNode` and a list of edits (a `Span` plus replacement text).
   `replace`, `add` and `remove` each record one edit; `output` splices
   the replacement bytes into a copy of the source. Edits are applied
   from the highest offset down so each edit's span is still valid when
   it is applied.

This guarantees "diff touches only the edited values": unchanged bytes
are copied verbatim from the source, and only the edited spans are
replaced.

## Consequences

- `Token`, `Event`, `Value`, `Parser`, `Composer`, and the conformance
  oracle are untouched; M1–M5 tests stay green.
- A `Span`/`TokenMark` mark layer and a new `Document` type are added to
  the scanner and library.
- `remove` deletes the whole line of a mapping entry (from the start of
  the line, including its leading indentation, through the trailing
  newline), so no dangling `key:` or stray indentation is left.
- `add` inserts the new entry after the mapping's last entry, copying the
  indentation of that entry's line so it matches the existing block.
- `output` splices on UTF-8 bytes (spans are byte offsets), so multibyte
  (non-ASCII) input round-trips correctly.
- Editing a value re-renders only that value's text; the surrounding
  bytes, comments, blank lines, anchors, aliases and key order are
  preserved verbatim.
