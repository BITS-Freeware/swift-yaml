# 0002 — Scanner emits block-collection tokens; parser consumes them

## Context

The M1 scanner tracks indentation internally (`indent`, `indents`,
`lastKeyColumn`) but never emits `blockMappingStart`, `blockSequenceStart`,
`blockMappingEnd`, `blockSequenceEnd`, or `key` tokens for implicit block
collections. For `a: b\nc: d` it produced `scalar value scalar value scalar`
with no collection tokens; for `- a\n- b` it produced `blockEntry scalar
blockEntry scalar`. The `blockMappingStart`/`blockSequenceStart`/`End` token
cases were dead.

The M2 parser must turn the token stream into the event stream, and the
oracle (`test.event`) requires `+MAP`/`-MAP`/`+SEQ`/`-SEQ` events for block
collections. A parser cannot infer block-collection boundaries from a token
stream that lacks them.

## Decision

Match libyaml/PyYAML exactly: the **scanner** emits the block-collection
tokens, tied to the indent stack.

- `fetch_block_entry` (`-`): if `add_indent(column)` succeeds, emit
  `blockSequenceStart` before `blockEntry`.
- `fetch_key` (`?`): if `add_indent(column)` succeeds, emit
  `blockMappingStart` before `key`.
- `fetch_value` (`:`): if a simple key is pending at this flow level, insert
  `key` (and `blockMappingStart` at the key's column if that increases the
  indent) before the `value` token. Otherwise, if `add_indent(column)`
  succeeds, emit `blockMappingStart` before `value`.
- `unwind_indent(column)`: while `indent > column`, pop the indent and emit
  `blockEnd`.
- At end of stream, emit `blockEnd` for every remaining open indent, then
  `streamEnd`.

There is a single `blockEnd` token (matching libyaml's single `BLOCK-END`
token), not separate mapping/sequence end tokens. The M2 parser pairs each
`blockEnd` with the most recent unmatched `blockMappingStart` or
`blockSequenceStart`.

The scanner tracks a `simpleKey` (token number + column) per flow level, set
when a scalar/anchor/tag could start a key and cleared when a key is
consumed or a new line begins. `lastKeyColumn` is replaced by the tracked
simple key's column.

The parser (M2) consumes these tokens and emits the corresponding
`mappingStart`/`sequenceStart`/`mappingEnd`/`sequenceEnd` events. It does
**not** do implicit tag resolution (plain scalars get no tag in the event
stream); explicit tags are resolved by the parser using the tag directives.

## Consequences

- The M1 spec-example scanner tests (ch. 5–8) that assert token streams for
  block collections must be regenerated to include the new tokens. The
  SpecDump tool does this.
- The scanner's public token contract changes: `blockMappingStart`,
  `blockSequenceStart`, `blockEnd`, and `key` are now emitted.
- The parser can be a straightforward state machine over the token stream.
