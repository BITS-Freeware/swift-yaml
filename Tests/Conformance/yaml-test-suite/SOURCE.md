# Source

This directory is a vendored copy of the data of the YAML test suite.

- Upstream: https://github.com/yaml/yaml-test-suite
- Branch: `data`
- Commit: `6ad3d2c62885d82fc349026c136ef560838fdf3d`
- License: MIT (see the `License` file in the upstream repository)

The `data` branch is generated from the suite's `src/*.yaml` definitions by
`bin/suite-to-data.pl`. Each case is a directory named by its 4-character
ID; multi-case directories contain numbered subdirectories (`00`, `01`, …).

Each case directory contains:

- `in.yaml` — the YAML input.
- `test.event` — the expected event stream (one event per line).
- `in.json` — the expected composed value, where present.
- `out.yaml` — the expected dumper output, where present.
- `emit.yaml` — the expected emitter output, where present.
- `error` — an empty marker file; its presence means the case must fail.
- `===` — a one-line description of the case.

See `docs/decisions/0001-test-suite-layout.md` for how `test.event` is
rendered and compared.
