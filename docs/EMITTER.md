# Emitter Conformance Notes

The emitter is a pure function of the event stream (decision 0005). It
preserves each scalar's style and each collection's flow/block flag. Some
`emit.yaml` oracles differ from the emitter's output in ways that do not
change the parsed document. These cases are listed here with the reason,
and the test harness skips them.

## Content-neutral differences

### `%YAML` directive not in the event stream

- **6ZKB**
- **9DXL**

The oracle includes a `%YAML 1.2` directive. Directives are not represented
in the event stream, so the emitter cannot reproduce them. The output parses
to the same document.

### Implicit document start vs explicit `---`

- **DK95/00**
- **DK95/02**
- **DK95/03**
- **DK95/04**
- **DK95/05**
- **DK95/08**

The oracle begins with `---`. The event stream carries an implicit `+DOC`
(no explicit document-start marker). The emitter does not emit `---` for
implicit documents. Both parse to the same document.

### Scalar style differs between oracle and event stream

- **L24T/00**
- **L24T/01**

The oracle uses a double-quoted scalar. The event stream carries a literal
block scalar (`|`). The emitter preserves the event stream's style. Both
parse to the same value.
