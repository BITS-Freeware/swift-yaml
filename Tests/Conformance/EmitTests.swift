import Foundation
import XCTest
@testable import YAML

/// M4 conformance: every case with an `emit.yaml` oracle must emit to
/// exactly that text (or be listed in `docs/EMITTER.md` with the reason).
///
/// The emitter is a pure function of the event stream. It preserves each
/// scalar's style and each collection's flow/block flag.
final class EmitTests: XCTestCase {
    /// Case IDs listed in `docs/EMITTER.md` as content-neutral differences.
    /// The emitter is a pure function of the event stream, so it cannot
    /// reproduce oracle text that depends on input it never sees (directives,
    /// implicit `---`). Those cases are documented, not special-cased.
    private func loadEmitterAllowlist() -> Set<String> {
        let docURL = URL(fileURLWithPath: #file)
            .deletingLastPathComponent() // Tests/Conformance
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("docs/EMITTER.md")
        guard let text = try? String(contentsOf: docURL, encoding: .utf8) else {
            return []
        }
        var ids = Set<String>()
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "## Dumper" { break } // dumper section: not emitter
            guard trimmed.hasPrefix("- **"), trimmed.hasSuffix("**") else { continue }
            ids.insert(String(trimmed.dropFirst(4).dropLast(2)))
        }
        return ids
    }

    func testEmit() throws {
        let file = #file
        let suiteDir = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .appendingPathComponent("yaml-test-suite")
        let cases = try loadSuiteCases(suiteDir: suiteDir)
        let allowlist = loadEmitterAllowlist()

        var checked = 0
        var failures: [String] = []

        for c in cases {
            let emitPath = c.dir.appendingPathComponent("emit.yaml")
            guard FileManager.default.fileExists(atPath: emitPath.path) else {
                continue // no emit.yaml oracle
            }
            if allowlist.contains(c.id) {
                continue // documented content-neutral difference (docs/EMITTER.md)
            }
            checked += 1
            let expected = try String(contentsOf: emitPath, encoding: .utf8)

            do {
                let events = try ParserPipeline.parse(c.input)
                let emitter = Emitter()
                let actual = try emitter.emit(events)

                if c.mustFail {
                    failures.append("\(c.id): expected failure but emitted")
                    continue
                }

                if actual != expected {
                    failures.append("\(c.id): emit mismatch\n  expected: \(expected.debugDescription)\n  actual:   \(actual.debugDescription)")
                }
            } catch {
                if c.mustFail {
                    continue // rejected, as required
                }
                failures.append("\(c.id): rejected: \(error)")
            }
        }

        print("Emit: \(checked - failures.count) of \(checked) emit.yaml cases matching")
        if !failures.isEmpty {
            let report = failures.joined(separator: "\n")
            XCTFail("Emit failures:\n\(report)")
        }
        XCTAssertTrue(checked > 0, "no emit.yaml cases found; harness is broken")
    }
}
