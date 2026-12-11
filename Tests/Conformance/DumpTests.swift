import Foundation
import XCTest
@testable import YAML

/// M4 conformance: every case with an `out.yaml` oracle must dump to
/// exactly that text (or be listed in `docs/EMITTER.md` with the reason).
///
/// The dumper is the emitter in canonical mode: it re-derives each scalar's
/// style from its content, converts flow collections to block, and
/// normalizes the `---` document marker.
final class DumpTests: XCTestCase {
    /// Case IDs listed in `docs/EMITTER.md` under the dumper section as
    /// content-neutral differences. The dumper is a pure function of the
    /// event stream, so it cannot reproduce oracle text that depends on
    /// input it never sees (directives, implicit `---`). Those cases are
    /// documented, not special-cased.
    private func loadDumperAllowlist() -> Set<String> {
        let docURL = URL(fileURLWithPath: #file)
            .deletingLastPathComponent() // Tests/Conformance
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("docs/EMITTER.md")
        guard let text = try? String(contentsOf: docURL, encoding: .utf8) else {
            return []
        }
        // Harvest IDs from the "## Dumper" section only.
        var inDumper = false
        var ids = Set<String>()
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("## ") {
                inDumper = (trimmed == "## Dumper")
                continue
            }
            guard inDumper, trimmed.hasPrefix("- **") else { continue }
            let rest = trimmed.dropFirst(4)
            guard let end = rest.firstIndex(of: "*") else { continue }
            ids.insert(String(rest[rest.startIndex..<end]))
        }
        return ids
    }

    func testDump() throws {
        let file = #file
        let suiteDir = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .appendingPathComponent("yaml-test-suite")
        let cases = try loadSuiteCases(suiteDir: suiteDir)
        let allowlist = loadDumperAllowlist()

        var checked = 0
        var failures: [String] = []

        for c in cases {
            let outPath = c.dir.appendingPathComponent("out.yaml")
            guard FileManager.default.fileExists(atPath: outPath.path) else {
                continue // no out.yaml oracle
            }
            if allowlist.contains(c.id) {
                continue // documented content-neutral difference (docs/EMITTER.md)
            }
            checked += 1
            let expected = try String(contentsOf: outPath, encoding: .utf8)

            do {
                let events = try ParserPipeline.parse(c.input)
                let dumper = Emitter(options: EmitterOptions(canonical: true))
                let actual = try dumper.emit(events)

                if c.mustFail {
                    failures.append("\(c.id): expected failure but dumped")
                    continue
                }

                if actual != expected {
                    failures.append("\(c.id): dump mismatch\n  expected: \(expected.debugDescription)\n  actual:   \(actual.debugDescription)")
                }
            } catch {
                if c.mustFail {
                    continue // rejected, as required
                }
                failures.append("\(c.id): rejected: \(error)")
            }
        }

        print("Dump: \(checked - failures.count) of \(checked) out.yaml cases matching")
        if !failures.isEmpty {
            let report = failures.joined(separator: "\n")
            XCTFail("Dump failures:\n\(report)")
        }
        XCTAssertTrue(checked > 0, "no out.yaml cases found; harness is broken")
    }
}
