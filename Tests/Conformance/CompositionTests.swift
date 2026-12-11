import Foundation
import XCTest
@testable import YAML

/// M3 conformance: every case with an `in.json` oracle must compose to
/// exactly that value.
///
/// Cases that carry an `error` marker must fail (they fail at scan time,
/// so they never reach the composer). Cases without an `in.json` are out
/// of scope for M3 (their `test.event` stream is already covered by M2).
final class CompositionTests: XCTestCase {
    func testComposition() throws {
        let file = #file
        let suiteDir = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .appendingPathComponent("yaml-test-suite")
        let cases = try loadSuiteCases(suiteDir: suiteDir)

        var checked = 0
        var failures: [String] = []

        for c in cases {
            let jsonPath = c.dir.appendingPathComponent("in.json")
            guard FileManager.default.fileExists(atPath: jsonPath.path) else {
                continue // no in.json oracle; M3 does not check it
            }
            checked += 1
            let jsonText = try String(contentsOf: jsonPath, encoding: .utf8)

            do {
                let events = try ParserPipeline.parse(c.input)
                let values = try Composer(events).compose()

                if c.mustFail {
                    failures.append("\(c.id): expected failure but composed")
                    continue
                }

                // An empty stream (no documents) composes to zero values
                // and has an empty oracle.
                if values.isEmpty {
                    if jsonText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        continue
                    }
                    failures.append("\(c.id): empty stream, but oracle is non-empty")
                    continue
                }

                // The oracle is a stream of concatenated JSON values, one
                // per document. Compare document by document.
                let expected = try JSONValue.parseAll(jsonText)
                if expected.count != values.count {
                    failures.append("\(c.id): \(values.count) document(s), oracle has \(expected.count)")
                    continue
                }
                for (i, doc) in expected.enumerated() where !orderInsensitiveEqual(values[i], doc) {
                    failures.append("\(c.id): document \(i) mismatch")
                }
            } catch {
                if c.mustFail {
                    continue // rejected, as required
                }
                failures.append("\(c.id): rejected: \(error)")
            }
        }

        print("Composition: \(checked - failures.count) of \(checked) in.json cases matching")
        if !failures.isEmpty {
            let report = failures.joined(separator: "\n")
            XCTFail("Composition failures:\n\(report)")
        }
        XCTAssertTrue(checked > 0, "no in.json cases found; harness is broken")
    }
}

/// Equality for comparing a composed value against a JSON oracle.
///
/// A JSON object has no key order, so two mappings are equal when they
/// hold the same key/value pairs in any order. Sequences and scalars
/// compare exactly, with one accommodation: the `in.json` oracle
/// serializes whole-number floats as integers (for example `450.00`
/// becomes `450`), so a whole-number float is equal to its integer.
/// This mirrors how the oracle is written; the composer itself still
/// produces the spec-correct float.
private func orderInsensitiveEqual(_ lhs: Value, _ rhs: Value) -> Bool {
    switch (lhs, rhs) {
    case (.mapping(let a), .mapping(let b)):
        guard a.count == b.count else { return false }
        for entry in a {
            guard let match = b.first(where: { $0.key == entry.key }) else {
                return false
            }
            if !orderInsensitiveEqual(match.value, entry.value) {
                return false
            }
        }
        return true
    case (.sequence(let a), .sequence(let b)):
        guard a.count == b.count else { return false }
        for (x, y) in zip(a, b) where !orderInsensitiveEqual(x, y) {
            return false
        }
        return true
    case (.float(let f), .int(let i)), (.int(let i), .float(let f)):
        return f.isFinite && f == f.rounded() && f == Double(i)
    default:
        return lhs == rhs
    }
}
