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

## Dumper

The dumper is canonical mode of the same event-driven emitter (decision
0005). The following `out.yaml` oracles differ from the dumper's output in
ways that do not change the parsed document.

### `---` and `...` placement

The emitter is a pure function of the event stream. It cannot see whether
an implicit `+DOC` was preceded by a `---` marker in the source, nor can it
see whether an implicit `-DOC` was followed by a `...` marker. The
oracles below differ only in the presence or absence of these markers, or
in the spacing after `---`.

- **2LFX**
- **4WA9**
- **652Z**
- **6WLZ**
- **6WPF**
- **6XDY**
- **9TFX**
- **B3HG**
- **EX5H**
- **EXG3**
- **F8F9**
- **K54U**
- **K858**
- **KSS4**
- **MUS6/02**
- **MUS6/03**
- **MUS6/04**
- **MUS6/05**
- **MUS6/06**
- **PUW8**
- **Q5MG**
- **Q8AD**
- **T4YY**
- **VJP3/01**
- **XLQ9**

### Block-scalar indent indicator for whitespace-only values

- **JEF9/00**
- **JEF9/01**
- **JEF9/02**

The oracles omit the indent indicator for whitespace-only block scalars
inside a sequence, while the dumper emits it. Both parse to the same
value. The dumper's rule (emit the indicator when the value is empty or
whitespace-only) is consistent with the mapping-context oracle `K858`,
which does carry the indicator.

### Scalar style re-derivation

The dumper re-derives scalar style from the event stream and options. For
the cases below the oracle keeps a quoted scalar plain, but the event
stream alone does not determine which: the same event shape is rendered
quoted by the oracle in other cases. The difference lives in the original
`in.yaml` (whether the source quotes were required to disambiguate),
which the event-driven emitter cannot see.

- **5T43** — a sequence of mappings with double-quoted keys. The oracle
  renders the keys plain (`- key: value`), but the identical event shape
  is rendered quoted in `9BXH` and `9SA2` (`- "single line":`). The
  dumper keeps the double quotes.
- **9MQT/00** — a double-quoted scalar root. The oracle renders it plain
  (`--- a ...x b`), but the identical event shape is rendered quoted in
  `6LVF`, `BEC7`, and `KSS4` (`--- "foo"`). The dumper keeps the double
  quotes.
