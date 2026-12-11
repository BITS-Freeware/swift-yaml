# Performance

Benchmark: `swift run Benchmark [megabytes]` (default 10). It generates a
document of the requested size (repeated `section_<i>` blocks, each a mapping
with a string, int, float, bool and a 3-element sequence), then times three
phases on the same event stream:

- **parse** — `Scanner(input).all()` + `Parser(tokens).parse()`
- **compose** — `Composer(events).composeSingle()`
- **emit** — `Emitter().emit(events)`

The run self-checks by re-parsing the emitted text and comparing it to the
composed value (`round-trip: ok`), so a performance run also validates the
round trip.

## Numbers

Debug build, Apple silicon, 2026-12-11.

| size | parse | compose | emit |
|------|-------|---------|------|
| 1 MB  | 0.378 s | 1.224 s | 0.063 s |
| 10 MB | 3.790 s | 0.610 s | 0.608 s |

All phases scale linearly with document size. The 10 MB run completes in about
10 seconds end to end.

## Note: compose was O(n²) before 2026-12-11

The first 1 MB run showed compose (1.224 s) far slower than emit (0.063 s),
and the 10 MB run did not finish within 120 s. The cause was the duplicate-key
check in the composer's mapping loop:

```swift
if entries.contains(where: { $0.key == key }) { throw ... }
```

a linear scan of every key seen so far, making compose quadratic in the number
of keys per mapping. The fix (2026-12-11) makes `Value` and `MappingEntry`
`Hashable` and uses a `Set<Value>` for O(1) membership:

```swift
if !seenKeys.insert(key).inserted { throw ... }
```

After the fix, compose is linear (0.610 s at 10 MB) and parse is the dominant
phase.
