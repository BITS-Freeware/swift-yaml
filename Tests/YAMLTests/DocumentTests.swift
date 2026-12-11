import XCTest
import YAML
import Foundation

final class DocumentTests: XCTestCase {
    /// Load the sample configuration fixture from the repository.
    private func fixture() throws -> String {
        let url = URL(fileURLWithPath: #file)
            .deletingLastPathComponent()
            .appendingPathComponent("fixtures/config.yaml")
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func lines(_ s: String) -> [String] {
        var l = s.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // Drop the single empty element produced by a trailing newline so
        // index math is stable whether or not the source ends in "\n".
        if let last = l.last, last.isEmpty { l.removeLast() }
        return l
    }

    /// Assert `after` is `before` with exactly one line changed.
    private func assertOnlyLineChanged(
        _ before: [String], _ after: [String],
        at index: Int, expected: String, file: StaticString = #file, line: UInt = #line
    ) {
        XCTAssertEqual(before.count, after.count, file: file, line: line)
        for i in before.indices where i != index {
            XCTAssertEqual(before[i], after[i], "line \(i) must be unchanged", file: file, line: line)
        }
        XCTAssertEqual(after[index], expected, file: file, line: line)
    }

    func testRoundTripPreservesSource() throws {
        let source = try fixture()
        let doc = try Document(source: source)
        XCTAssertEqual(doc.output, source, "no edits must leave the source byte-for-byte identical")
    }

    func testReplaceDoubleQuotedScalar() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.replace(at: ["app", "name"], with: .string("renamed"))
        assertOnlyLineChanged(lines(source), lines(doc.output), at: 3, expected: "  name: renamed")
    }

    func testReplaceIntScalar() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.replace(at: ["app", "retries"], with: .int(5))
        assertOnlyLineChanged(lines(source), lines(doc.output), at: 6, expected: "  retries: 5")
    }

    func testReplaceNestedValue() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.replace(at: ["app", "limits", "max"], with: .int(250))
        assertOnlyLineChanged(lines(source), lines(doc.output), at: 10, expected: "    max: 250")
    }

    func testReplacePreservesAnchorsAndAliases() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.replace(at: ["production", "color"], with: .string("green"))
        let out = doc.output
        assertOnlyLineChanged(lines(source), lines(out), at: 16, expected: "  color: green")
        XCTAssertTrue(out.contains("&defaults"), "anchor must survive")
        XCTAssertTrue(out.contains("*defaults"), "alias must survive")
    }

    func testAddNestedKeyIsIndented() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.add(at: ["app", "limits"], key: "mid", value: .int(50))
        let before = lines(source)
        let after = lines(doc.output)
        XCTAssertEqual(after.count, before.count + 1)
        // The new line is inserted after `min: 0` (index 11).
        XCTAssertEqual(after[12], "    mid: 50")
        for i in 0..<12 { XCTAssertEqual(before[i], after[i]) }
        for i in 12..<before.count { XCTAssertEqual(before[i], after[i + 1]) }
    }

    func testAddTopLevelKey() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.add(at: [], key: "env", value: .string("prod"))
        let before = lines(source)
        let after = lines(doc.output)
        XCTAssertEqual(after.count, before.count + 1)
        XCTAssertEqual(after[before.count], "env: prod")
        for i in before.indices { XCTAssertEqual(before[i], after[i]) }
    }

    func testRemoveWholeLine() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.remove(at: ["app", "debug"])
        let before = lines(source)
        let after = lines(doc.output)
        XCTAssertEqual(after.count, before.count - 1)
        // `debug: false` is line 5; everything before stays, everything after shifts up.
        for i in 0..<5 { XCTAssertEqual(before[i], after[i]) }
        for i in 5..<after.count { XCTAssertEqual(before[i + 1], after[i]) }
        XCTAssertFalse(doc.output.contains("debug:"))
    }

    func testMultipleEditsTouchOnlyEditedValues() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        try doc.replace(at: ["app", "name"], with: .string("renamed"))
        try doc.replace(at: ["app", "retries"], with: .int(5))
        try doc.remove(at: ["app", "debug"])
        let out = doc.output
        let before = lines(source)
        let after = lines(out)
        XCTAssertEqual(after.count, before.count - 1)
        // name (3) and retries (6) changed; debug (5) removed.
        XCTAssertEqual(after[3], "  name: renamed")
        XCTAssertEqual(after[5], "  retries: 5")
        // Lines before the removal are unchanged.
        for i in [0, 1, 2, 4] {
            XCTAssertEqual(before[i], after[i], "line \(i) must be unchanged")
        }
        // Lines after the removal shift up by one (skip the edited retries line at 5).
        for i in 6..<after.count {
            XCTAssertEqual(before[i + 1], after[i], "line \(i) must be unchanged")
        }
    }

    func testMultibyteValueRoundTrips() throws {
        let source = "name: café\ncount: 2\n"
        var doc = try Document(source: source)
        try doc.replace(at: ["name"], with: .string("naïve"))
        XCTAssertEqual(doc.output, "name: naïve\ncount: 2\n")
    }

    func testAddNestedMappingIsIndented() throws {
        let source = try fixture()
        var doc = try Document(source: source)
        let before = lines(source)
        try doc.add(at: ["app"], key: "logging", value: .mapping([
            MappingEntry(key: .string("level"), value: .string("info")),
            MappingEntry(key: .string("file"), value: .string("/tmp/log.txt")),
        ]))
        let after = lines(doc.output)
        // `app`'s last entry is `limits` (a nested mapping), so the new
        // key is appended after `limits`'s last child (`min: 0`, line 11).
        // `logging:` is at the app indent (2 spaces); its children at 4.
        XCTAssertEqual(after[12], "  logging:")
        XCTAssertEqual(after[13], "    level: info")
        XCTAssertEqual(after[14], "    file: /tmp/log.txt")
        XCTAssertEqual(after[15], "defaults: &defaults")
        // Every other line is unchanged.
        for i in before.indices where !(12...14).contains(i) {
            let expectedIndex = i < 12 ? i : i + 3
            XCTAssertEqual(before[i], after[expectedIndex], "line \(i) must be unchanged")
        }
    }

    func testReplaceScalarWithSequenceIsIndented() throws {
        let source = "app:\n  retries: 3\n  timeout: 30.5\n"
        var doc = try Document(source: source)
        try doc.replace(at: ["app", "retries"], with: .sequence([
            .int(1), .int(2), .int(3),
        ]))
        XCTAssertEqual(doc.output, "app:\n  retries:\n    - 1\n    - 2\n    - 3\n  timeout: 30.5\n")
    }

    func testAddSequenceValueIsIndented() throws {
        let source = "app:\n  retries: 3\n"
        var doc = try Document(source: source)
        try doc.add(at: ["app"], key: "tags", value: .sequence([.string("a"), .string("b")]))
        XCTAssertEqual(doc.output, "app:\n  retries: 3\n  tags:\n    - a\n    - b\n")
    }
}
