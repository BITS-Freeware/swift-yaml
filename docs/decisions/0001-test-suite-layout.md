# 0001 — Vendored YAML test suite layout and `test.event` format

## Context

The oracle is the YAML test suite (github.com/yaml/yaml-test-suite). The
`data` branch (the one we vendor) is *generated* from `src/*.yaml` by
`bin/suite-to-data.pl`. Each case is a directory named by its 4-char ID.
Single-case dirs hold the files directly; multi-case dirs (19 of them) hold
numbered subdirs (`00`, `01`, …) each with its own files.

A case dir contains:
- `in.yaml` — the YAML input (may be empty, e.g. `AVM7`).
- `test.event` — the expected event stream (the oracle for M1/M2).
- `in.json` — the expected composed value, where present (M3).
- `out.yaml` — the expected dumper output, where present (M4).
- `emit.yaml` — the expected emitter output, where present (M4).
- `error` — an empty marker file; its presence means the case must fail.
- `===` — a one-line human description (the old `test.yaml` `name` field).

Counts at the vendored commit: 402 cases (333 single + 69 multi-case
subdirs), 95 error cases, 282 with `in.json`, 249 with `out.yaml`, 55 with
`emit.yaml`.

## Decision

We vendor the `data` branch as-is under
`Tests/Conformance/yaml-test-suite/` and treat `test.event` as the exact
oracle. The harness renders our events to the *same* line format the
upstream generator (`YAML::PP::Common::event_to_test_suite`) uses and
compares line-for-line, so we match the oracle's quirks exactly:

- `+STR` / `-STR` — stream start / end.
- `+DOC` / `-DOC` — document start / end; `+DOC ---` / `-DOC ...` when the
  marker is explicit (non-implicit).
- `+MAP` / `-MAP`, `+SEQ` / `-SEQ` — collection start / end. A flow-style
  empty collection appends ` {}` / ` []`.
- `=VAL <style><content>` — scalar. `<style>` is `:` plain, `'` single,
  `"` double, `|` literal, `>` folded.
- `=ALI *<anchor>` — alias.
- Properties precede the style/content: ` &<anchor>` then ` <tag>`.

Scalar content escaping (applied to the value before rendering):
`\`→`\\`, tab→`\t`, CR→`\r`, LF→`\n`, backspace→`\b`. No other escaping;
the value is otherwise verbatim (including any leading/trailing spaces).

The `test.event` file is the `tree` field with leading whitespace on each
line stripped and trailing newlines collapsed to one, so each event is one
line with no indentation.

## Consequences

- The harness must parse `test.event` back into events (to know the count
  and to detect "a listed case started passing") and render our events to
  the same lines (to compare). Both directions are implemented in
  `Tests/Conformance/EventParser.swift`.
- `out.yaml` is the *dumper* output and `emit.yaml` is the *emitter*
  output; both are M4 oracles. `in.json` is the M3 oracle.
- The suite is MIT-licensed; `SOURCE.md` names the upstream commit.
