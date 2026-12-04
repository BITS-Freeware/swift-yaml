import XCTest
@testable import YAML

/// M1: Scanner tests named after the YAML 1.2.2 specification's numbered
/// examples for chapters 5 to 8. Each test feeds the example's `in.yaml`
/// (from the vendored test suite) through the scanner and asserts the token
/// stream. The example number appears in every test name, per the ROADMAP
/// oracle ("the example number in each test name").
final class ScannerSpecExamples: XCTestCase {

    // MARK: - Helpers

    private func tokens(_ input: String) throws -> [Token] {
        try Scanner(input).all()
    }

    private func body(_ input: String) throws -> [Token] {
        let all = try tokens(input)
        XCTAssertEqual(all.first, .streamStart)
        XCTAssertEqual(all.last, .streamEnd)
        return Array(all.dropFirst().dropLast())
    }

    private func assertError(_ input: String, file: StaticString = #filePath,
                             line: UInt = #line) {
        XCTAssertThrowsError(try tokens(input), file: file, line: line) { error in
            XCTAssertTrue(error is ScannerError,
                          "expected ScannerError, got \(type(of: error))")
        }
    }

    // MARK: - Chapter 5: indicators

    /// 5.3 Block structure indicators.
    func testSpecExample5_3_BlockStructureIndicators() throws {
        let input = """
        sequence:
        - one
        - two
        mapping:
          ? sky
          : blue
          sea : green
        """
        XCTAssertEqual(try body(input),
                       [.scalar(value: "sequence", style: .plain),
                        .value,
                        .blockEntry,
                        .scalar(value: "one", style: .plain),
                        .blockEntry,
                        .scalar(value: "two", style: .plain),
                        .scalar(value: "mapping", style: .plain),
                        .value,
                        .key,
                        .scalar(value: "sky", style: .plain),
                        .value,
                        .scalar(value: "blue", style: .plain),
                        .scalar(value: "sea", style: .plain),
                        .value,
                        .scalar(value: "green", style: .plain)])
    }

    /// 5.4 Flow collection indicators.
    func testSpecExample5_4_FlowCollectionIndicators() throws {
        let input = """
        sequence: [ one, two, ]
        mapping: { sky: blue, sea: green }
        """
        XCTAssertEqual(try body(input),
                       [.scalar(value: "sequence", style: .plain),
                        .value,
                        .flowSequenceStart,
                        .scalar(value: "one", style: .plain),
                        .flowEntry,
                        .scalar(value: "two", style: .plain),
                        .flowEntry,
                        .flowSequenceEnd,
                        .scalar(value: "mapping", style: .plain),
                        .value,
                        .flowMappingStart,
                        .scalar(value: "sky", style: .plain),
                        .value,
                        .scalar(value: "blue", style: .plain),
                        .flowEntry,
                        .scalar(value: "sea", style: .plain),
                        .value,
                        .scalar(value: "green", style: .plain),
                        .flowMappingEnd])
    }

    /// 5.5 Comment indicator.
    func testSpecExample5_5_CommentIndicator() throws {
        XCTAssertEqual(try body("# Comment only.\n"), [])
    }

    /// 5.6 Node property indicators.
    func testSpecExample5_6_NodePropertyIndicators() throws {
        let input = """
        anchored: !local &anchor value
        alias: *anchor
        """
        XCTAssertEqual(try body(input),
                       [.scalar(value: "anchored", style: .plain),
                        .value,
                        .tag(handle: nil, suffix: "local"),
                        .anchor(anchor: "anchor"),
                        .scalar(value: "value", style: .plain),
                        .scalar(value: "alias", style: .plain),
                        .value,
                        .alias(anchor: "anchor")])
    }

    /// 5.7 Block scalar indicators.
    func testSpecExample5_7_BlockScalarIndicators() throws {
        let input = """
        literal: |
          some
          text
        folded: >
          some
          text
        """
        XCTAssertEqual(try body(input),
                       [.scalar(value: "literal", style: .plain),
                        .value,
                        .scalar(value: "some\ntext\n", style: .literal),
                        .scalar(value: "folded", style: .plain),
                        .value,
                        .scalar(value: "some text\n", style: .folded)])
    }

    /// 5.8 Quoted scalar indicators.
    func testSpecExample5_8_QuotedScalarIndicators() throws {
        let input = """
        single: 'text'
        double: "text"
        """
        XCTAssertEqual(try body(input),
                       [.scalar(value: "single", style: .plain),
                        .value,
                        .scalar(value: "text", style: .singleQuoted),
                        .scalar(value: "double", style: .plain),
                        .value,
                        .scalar(value: "text", style: .doubleQuoted)])
    }

    /// 5.9 Directive indicator.
    func testSpecExample5_9_DirectiveIndicator() throws {
        let input = """
        %YAML 1.2
        --- text
        """
        XCTAssertEqual(try body(input),
                       [.versionDirective(major: 1, minor: 2),
                        .documentStart,
                        .scalar(value: "text", style: .plain)])
    }

    /// 5.12 Tabs and spaces.
    func testSpecExample5_12_TabsAndSpaces() throws {
        let input = "# Tabs and spaces\n"
            + "quoted: \"Quoted \t\"\n"
            + "block:\t|\n"
            + "  void main() {\n"
            + "  \tprintf(\"Hello, world!\\n\");\n"
            + "  }\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "quoted", style: .plain),
                        .value,
                        .scalar(value: "Quoted \t", style: .doubleQuoted),
                        .scalar(value: "block", style: .plain),
                        .value,
                        .scalar(value: "void main() {\n\tprintf(\"Hello, world!\\n\");\n}\n",
                                style: .literal)])
    }
}
