# 0001: Pin the Linux CI runner to ubuntu-24.04

## Context

`ubuntu-latest` moved to Ubuntu 26.04, which `swift-actions/setup-swift@v2`
does not support ("Version \"26.04\" of Ubuntu is not supported"). The CI run
on `4db929f` failed in the setup step before any build or test ran.

## Decision

Pin the Linux leg of the CI matrix to `ubuntu-24.04` (LTS, supported by
`setup-swift@v2`), and keep `macos-latest` for the macOS leg. The pinned
runner is recorded in `ROADMAP.md` (Fixed choices) and
`.github/workflows/ci.yml`.

## Consequences

- CI is green again and the Linux leg is stable until `setup-swift` gains
  26.04 support or we move to a newer action.
- If `ubuntu-latest` becomes supported again, it may be restored in a later
  commit; the pin is a choice, not a constraint.
