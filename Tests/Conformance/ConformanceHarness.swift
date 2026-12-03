import Foundation
import XCTest
@testable import YAML

/// One vendored test-suite case.
struct SuiteCase: Sendable {
    /// Relative path from the suite root, e.g. `229Q` or `3RLN/00`.
    let id: String
    let dir: URL
    let input: String
    let oracle: String
    let mustFail: Bool
}

/// Load every case under the vendored suite directory.
///
/// A case is any directory that contains an `in.yaml`. Single-case
/// directories hold the files directly; multi-case directories hold
/// numbered subdirectories, each of which is its own case.
///
/// Uses only the long-standing `FileManager` APIs so it builds on Linux
/// (CI) as well as macOS.
func loadSuiteCases(suiteDir: URL) throws -> [SuiteCase] {
    let fm = FileManager.default
    let base = suiteDir.path
    var cases: [SuiteCase] = []
    let entries = try fm.contentsOfDirectory(atPath: base).sorted()
    for name in entries {
        // `name` and `tags` are symlink-based index directories (by case
        // name and by tag), not sets of cases. The real cases are the
        // top-level 4-character ID directories.
        if name == "name" || name == "tags" { continue }
        let dirPath = base + "/" + name
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: dirPath, isDirectory: &isDir), isDir.boolValue else { continue }
        // A top-level case dir either has in.yaml directly (single case) or
        // only numbered subdirs (multi-case). Discover both.
        if fm.fileExists(atPath: dirPath + "/in.yaml") {
            cases.append(try makeCase(id: name, dir: URL(fileURLWithPath: dirPath)))
        } else {
            let subs = try fm.contentsOfDirectory(atPath: dirPath).sorted()
            for sub in subs {
                let subPath = dirPath + "/" + sub
                var subIsDir: ObjCBool = false
                guard fm.fileExists(atPath: subPath, isDirectory: &subIsDir), subIsDir.boolValue else { continue }
                if fm.fileExists(atPath: subPath + "/in.yaml") {
                    let rel = name + "/" + sub
                    cases.append(try makeCase(id: rel, dir: URL(fileURLWithPath: subPath)))
                }
            }
        }
    }
    return cases
}

private func makeCase(id: String, dir: URL) throws -> SuiteCase {
    let input = try String(contentsOf: dir.appendingPathComponent("in.yaml"), encoding: .utf8)
    let oracle = try String(contentsOf: dir.appendingPathComponent("test.event"), encoding: .utf8)
    let mustFail = FileManager.default.fileExists(atPath: dir.appendingPathComponent("error").path)
    return SuiteCase(id: id, dir: dir, input: input, oracle: oracle, mustFail: mustFail)
}

/// The M0 parser stub.
///
/// It handles the empty document (a stream with no content) and rejects
/// everything else. This is the baseline the conformance harness runs
/// against at M0; the real scanner/parser replace it in M1/M2.
enum StubParser {
    static func parse(_ input: String) throws -> [Event] {
        // Strip a leading BOM if present.
        var s = input
        if s.hasPrefix("\u{FEFF}") { s = String(s.dropFirst()) }
        // An empty (or whitespace/comment-only) document is just a stream.
        // For M0 we treat only the truly-empty input as parseable; the real
        // scanner handles whitespace and comments in M1.
        if s.isEmpty {
            return [.streamStart, .streamEnd]
        }
        throw StubError.notImplemented
    }

    enum StubError: Error {
        case notImplemented
    }
}

/// Run the conformance harness.
///
/// Returns a human-readable report and the number of passing cases.
/// Enforces the `expected-failures.txt` contract:
/// - a case that fails but is NOT listed is a hard failure;
/// - a case that is listed but now PASSES is a hard failure (the list must
///   shrink, so remove it).
@discardableResult
func runConformance(suiteDir: URL, expectedFailuresPath: URL) throws -> (report: String, passing: Int, total: Int) {
    let cases = try loadSuiteCases(suiteDir: suiteDir)
    let expected = try loadExpectedFailures(path: expectedFailuresPath)

    var passing = 0
    var lines: [String] = []
    var unexpectedFailures: [String] = []
    var nowPassing: [String] = []

    for c in cases {
        let result = evaluate(c)
        let ok = result.matches
        if ok { passing += 1 }
        if let reason = expected[c.id] {
            if ok {
                nowPassing.append("\(c.id) (was: \(reason))")
            }
        } else if !ok {
            unexpectedFailures.append("\(c.id): \(result.detail)")
        }
        lines.append("\(ok ? "PASS" : "FAIL")  \(c.id)\(result.detail.isEmpty ? "" : "  — " + result.detail)")
    }

    var report = lines.joined(separator: "\n")
    report += "\n\n"
    report += "Passing: \(passing) of \(cases.count)\n"

    if !unexpectedFailures.isEmpty {
        report += "\nUNEXPECTED FAILURES (not in expected-failures.txt):\n"
        report += unexpectedFailures.joined(separator: "\n") + "\n"
    }
    if !nowPassing.isEmpty {
        report += "\nNOW PASSING (remove from expected-failures.txt):\n"
        report += nowPassing.joined(separator: "\n") + "\n"
    }

    if !unexpectedFailures.isEmpty || !nowPassing.isEmpty {
        throw ConformanceError(report: report)
    }
    return (report, passing, cases.count)
}

private struct CaseResult {
    let matches: Bool
    let detail: String
}

private func evaluate(_ c: SuiteCase) -> CaseResult {
    do {
        let events = try StubParser.parse(c.input)
        let rendered = renderEvents(events)
        if c.mustFail {
            // We were supposed to reject but produced a stream.
            return CaseResult(matches: false, detail: "expected failure but parsed")
        }
        if rendered == c.oracle {
            return CaseResult(matches: true, detail: "")
        }
        return CaseResult(matches: false, detail: "stream mismatch")
    } catch {
        if c.mustFail {
            // We rejected, as required.
            return CaseResult(matches: true, detail: "rejected (expected)")
        }
        return CaseResult(matches: false, detail: "rejected: \(error)")
    }
}

func loadExpectedFailures(path: URL) throws -> [String: String] {
    guard FileManager.default.fileExists(atPath: path.path) else { return [:] }
    let text = try String(contentsOf: path, encoding: .utf8)
    var map: [String: String] = [:]
    for raw in text.split(separator: "\n") {
        let line = raw
        if line.hasPrefix("#") { continue }
        if line.isEmpty { continue }
        // Format: <case-id>  <reason>
        let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let id = parts.first else { continue }
        let reason = parts.count > 1 ? String(parts[1]) : ""
        map[String(id)] = reason
    }
    return map
}

struct ConformanceError: Error, CustomStringConvertible {
    let report: String
    var description: String { report }
}

final class ConformanceTests: XCTestCase {
    func testConformance() throws {
        let file = #file
        let suiteDir = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .appendingPathComponent("yaml-test-suite")
        let expectedPath = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .appendingPathComponent("expected-failures.txt")

        let (report, passing, total) = try runConformance(
            suiteDir: suiteDir,
            expectedFailuresPath: expectedPath
        )
        // Print the summary (not the full per-case list) so the log stays
        // small. The full list is available via the failure message.
        print("Conformance: \(passing) of \(total) cases passing")
        XCTAssertTrue(passing > 0, "no cases passing; harness or stub is broken")
        // The report is attached on failure so the diff is visible.
        _ = report
    }
}
