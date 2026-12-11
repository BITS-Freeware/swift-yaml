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

// MARK: - spec-example-5-12-tabs-and-spaces
func testSpecExample5_12_tabs_and_spaces() throws {
    let input = "# Tabs and spaces\nquoted: \"Quoted \t\"\nblock:\t|\n  void main() {\n  \tprintf(\"Hello, world!\\n\");\n  }\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "quoted", style: .plain),
                       .value,
                       .scalar(value: "Quoted \t", style: .doubleQuoted),
                       .key,
                       .scalar(value: "block", style: .plain),
                       .value,
                       .scalar(value: "void main() {\n\tprintf(\"Hello, world!\\n\");\n}\n", style: .literal),
                       .blockEnd]
    )
}

// MARK: - spec-example-5-3-block-structure-indicators
func testSpecExample5_3_block_structure_indicators() throws {
    let input = "sequence:\n- one\n- two\nmapping:\n  ? sky\n  : blue\n  sea : green\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "sequence", style: .plain),
                       .value,
                       .blockEntry,
                       .scalar(value: "one", style: .plain),
                       .blockEntry,
                       .scalar(value: "two", style: .plain),
                       .key,
                       .scalar(value: "mapping", style: .plain),
                       .value,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "sky", style: .plain),
                       .value,
                       .scalar(value: "blue", style: .plain),
                       .key,
                       .scalar(value: "sea", style: .plain),
                       .value,
                       .scalar(value: "green", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-5-4-flow-collection-indicators
func testSpecExample5_4_flow_collection_indicators() throws {
    let input = "sequence: [ one, two, ]\nmapping: { sky: blue, sea: green }\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "sequence", style: .plain),
                       .value,
                       .flowSequenceStart,
                       .scalar(value: "one", style: .plain),
                       .flowEntry,
                       .scalar(value: "two", style: .plain),
                       .flowEntry,
                       .flowSequenceEnd,
                       .key,
                       .scalar(value: "mapping", style: .plain),
                       .value,
                       .flowMappingStart,
                       .key,
                       .scalar(value: "sky", style: .plain),
                       .value,
                       .scalar(value: "blue", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "sea", style: .plain),
                       .value,
                       .scalar(value: "green", style: .plain),
                       .flowMappingEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-5-5-comment-indicator
func testSpecExample5_5_comment_indicator() throws {
    let input = "# Comment only.\n"
    XCTAssertEqual(try body(input),
                       []
    )
}

// MARK: - spec-example-5-6-node-property-indicators
func testSpecExample5_6_node_property_indicators() throws {
    let input = "anchored: !local &anchor value\nalias: *anchor\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "anchored", style: .plain),
                       .value,
                       .tag(handle: "!", suffix: "local"),
                       .anchor(anchor: "anchor"),
                       .scalar(value: "value", style: .plain),
                       .key,
                       .scalar(value: "alias", style: .plain),
                       .value,
                       .alias(anchor: "anchor"),
                       .blockEnd]
    )
}

// MARK: - spec-example-5-7-block-scalar-indicators
func testSpecExample5_7_block_scalar_indicators() throws {
    let input = "literal: |\n  some\n  text\nfolded: >\n  some\n  text\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "literal", style: .plain),
                       .value,
                       .scalar(value: "some\ntext\n", style: .literal),
                       .key,
                       .scalar(value: "folded", style: .plain),
                       .value,
                       .scalar(value: "some text\n", style: .folded),
                       .blockEnd]
    )
}

// MARK: - spec-example-5-8-quoted-scalar-indicators
func testSpecExample5_8_quoted_scalar_indicators() throws {
    let input = "single: 'text'\ndouble: \"text\"\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "single", style: .plain),
                       .value,
                       .scalar(value: "text", style: .singleQuoted),
                       .key,
                       .scalar(value: "double", style: .plain),
                       .value,
                       .scalar(value: "text", style: .doubleQuoted),
                       .blockEnd]
    )
}

// MARK: - spec-example-5-9-directive-indicator
func testSpecExample5_9_directive_indicator() throws {
    let input = "%YAML 1.2\n--- text\n"
    XCTAssertEqual(try body(input),
                       [.versionDirective(major: 1, minor: 2),
                       .documentStart,
                       .scalar(value: "text", style: .plain)]
    )
}

// MARK: - spec-example-6-1-indentation-spaces
func testSpecExample6_1_indentation_spaces() throws {
    let input = "  # Leading comment line spaces are\n   # neither content nor indentation.\n    \nNot indented:\n By one space: |\n    By four\n      spaces\n Flow style: [    # Leading spaces\n   By two,        # in flow style\n  Also by two,    # are neither\n  \tStill by two   # content nor\n    ]             # indentation.\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "Not indented", style: .plain),
                       .value,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "By one space", style: .plain),
                       .value,
                       .scalar(value: "By four\n  spaces\n", style: .literal),
                       .key,
                       .scalar(value: "Flow style", style: .plain),
                       .value,
                       .flowSequenceStart,
                       .scalar(value: "By two", style: .plain),
                       .flowEntry,
                       .scalar(value: "Also by two", style: .plain),
                       .flowEntry,
                       .scalar(value: "Still by two", style: .plain),
                       .flowSequenceEnd,
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-6-10-comment-lines
func testSpecExample6_10_comment_lines() throws {
    let input = "  # Comment\n   \n\n\n"
    XCTAssertEqual(try body(input),
                       []
    )
}

// MARK: - spec-example-6-11-multi-line-comments
func testSpecExample6_11_multi_line_comments() throws {
    let input = "key:    # Comment\n        # lines\n  value\n\n\n"
    // The trailing line breaks are not part of the scalar (conformance
    // case P94K, whose input is identical, expects the value "value").
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "key", style: .plain),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-12-separation-spaces
func testSpecExample6_12_separation_spaces() throws {
    let input = "{ first: Sammy, last: Sosa }:\n# Statistics:\n  hr:  # Home runs\n     65\n  avg: # Average\n   0.278\n"
    // A flow mapping used as a key: the outer block mapping's key is the flow
    // mapping, and its value is the indented block mapping. (Conformance
    // case Q9WF, whose input is identical, is the oracle.)
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .flowMappingStart,
                       .key,
                       .scalar(value: "first", style: .plain),
                       .value,
                       .scalar(value: "Sammy", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "last", style: .plain),
                       .value,
                       .scalar(value: "Sosa", style: .plain),
                       .flowMappingEnd,
                       .value,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "hr", style: .plain),
                       .value,
                       .scalar(value: "65", style: .plain),
                       .key,
                       .scalar(value: "avg", style: .plain),
                       .value,
                       .scalar(value: "0.278", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-6-13-reserved-directives
func testSpecExample6_13_reserved_directives() throws {
    let input = "%FOO  bar baz # Should be ignored\n              # with a warning.\n--- \"foo\"\n"
    XCTAssertEqual(try body(input),
                       [.documentStart,
                       .scalar(value: "foo", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-6-14-yaml-directive
func testSpecExample6_14_yaml_directive() throws {
    let input = "%YAML 1.3 # Attempt parsing\n          # with a warning\n---\n\"foo\"\n"
    XCTAssertEqual(try body(input),
                       [.versionDirective(major: 1, minor: 3),
                       .documentStart,
                       .scalar(value: "foo", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-6-16-tag-directive
func testSpecExample6_16_tag_directive() throws {
    let input = "%TAG !yaml! tag:yaml.org,2002:\n---\n!yaml!str \"foo\"\n"
    XCTAssertEqual(try body(input),
                       [.tagDirective(handle: "!yaml!", prefix: "tag:yaml.org,2002:"),
                       .documentStart,
                       .tag(handle: "!yaml!", suffix: "str"),
                       .scalar(value: "foo", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-6-18-primary-tag-handle
func testSpecExample6_18_primary_tag_handle() throws {
    let input = "# Private\n!foo \"bar\"\n...\n# Global\n%TAG ! tag:example.com,2000:app/\n---\n!foo \"bar\"\n"
    XCTAssertEqual(try body(input),
                       [.tag(handle: "!", suffix: "foo"),
                       .scalar(value: "bar", style: .doubleQuoted),
                       .documentEnd,
                       .tagDirective(handle: "!", prefix: "tag:example.com,2000:app/"),
                       .documentStart,
                       .tag(handle: "!", suffix: "foo"),
                       .scalar(value: "bar", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-6-19-secondary-tag-handle
func testSpecExample6_19_secondary_tag_handle() throws {
    let input = "%TAG !! tag:example.com,2000:app/\n---\n!!int 1 - 3 # Interval, not integer\n"
    XCTAssertEqual(try body(input),
                       [.tagDirective(handle: "!!", prefix: "tag:example.com,2000:app/"),
                       .documentStart,
                       .tag(handle: "!!", suffix: "int"),
                       .scalar(value: "1 - 3", style: .plain)]
    )
}

// MARK: - spec-example-6-2-indentation-indicators
func testSpecExample6_2_indentation_indicators() throws {
    let input = "? a\n: -\tb\n  -  -\tc\n     - d\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "a", style: .plain),
                       .value,
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "b", style: .plain),
                       .blockEntry,
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "c", style: .plain),
                       .blockEntry,
                       .scalar(value: "d", style: .plain),
                       .blockEnd,
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-6-20-tag-handles
func testSpecExample6_20_tag_handles() throws {
    let input = "%TAG !e! tag:example.com,2000:app/\n---\n!e!foo \"bar\"\n"
    XCTAssertEqual(try body(input),
                       [.tagDirective(handle: "!e!", prefix: "tag:example.com,2000:app/"),
                       .documentStart,
                       .tag(handle: "!e!", suffix: "foo"),
                       .scalar(value: "bar", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-6-21-local-tag-prefix
func testSpecExample6_21_local_tag_prefix() throws {
    let input = "%TAG !m! !my-\n--- # Bulb here\n!m!light fluorescent\n...\n%TAG !m! !my-\n--- # Color here\n!m!light green\n"
    XCTAssertEqual(try body(input),
                       [.tagDirective(handle: "!m!", prefix: "!my-"),
                       .documentStart,
                       .tag(handle: "!m!", suffix: "light"),
                       .scalar(value: "fluorescent", style: .plain),
                       .documentEnd,
                       .tagDirective(handle: "!m!", prefix: "!my-"),
                       .documentStart,
                       .tag(handle: "!m!", suffix: "light"),
                       .scalar(value: "green", style: .plain)]
    )
}

// MARK: - spec-example-6-22-global-tag-prefix
func testSpecExample6_22_global_tag_prefix() throws {
    let input = "%TAG !e! tag:example.com,2000:app/\n---\n- !e!foo \"bar\"\n"
    XCTAssertEqual(try body(input),
                       [.tagDirective(handle: "!e!", prefix: "tag:example.com,2000:app/"),
                       .documentStart,
                       .blockSequenceStart,
                       .blockEntry,
                       .tag(handle: "!e!", suffix: "foo"),
                       .scalar(value: "bar", style: .doubleQuoted),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-23-node-properties
func testSpecExample6_23_node_properties() throws {
    let input = "!!str &a1 \"foo\":\n  !!str bar\n&a2 baz : *a1\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .tag(handle: "!!", suffix: "str"),
                       .anchor(anchor: "a1"),
                       .scalar(value: "foo", style: .doubleQuoted),
                       .value,
                       .tag(handle: "!!", suffix: "str"),
                       .scalar(value: "bar", style: .plain),
                       .key,
                       .anchor(anchor: "a2"),
                       .scalar(value: "baz", style: .plain),
                       .value,
                       .alias(anchor: "a1"),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-24-verbatim-tags
func testSpecExample6_24_verbatim_tags() throws {
    let input = "!<tag:yaml.org,2002:str> foo :\n  !<!bar> baz\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .tag(handle: nil, suffix: "tag:yaml.org,2002:str"),
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .tag(handle: nil, suffix: "!bar"),
                       .scalar(value: "baz", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-26-tag-shorthands
func testSpecExample6_26_tag_shorthands() throws {
    let input = "%TAG !e! tag:example.com,2000:app/\n---\n- !local foo\n- !!str bar\n- !e!tag%21 baz\n"
    XCTAssertEqual(try body(input),
                       [.tagDirective(handle: "!e!", prefix: "tag:example.com,2000:app/"),
                       .documentStart,
                       .blockSequenceStart,
                       .blockEntry,
                       .tag(handle: "!", suffix: "local"),
                       .scalar(value: "foo", style: .plain),
                       .blockEntry,
                       .tag(handle: "!!", suffix: "str"),
                       .scalar(value: "bar", style: .plain),
                       .blockEntry,
                       .tag(handle: "!e!", suffix: "tag%21"),
                       .scalar(value: "baz", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-28-non-specific-tags
func testSpecExample6_28_non_specific_tags() throws {
    let input = "# Assuming conventional resolution:\n- \"12\"\n- 12\n- ! 12\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "12", style: .doubleQuoted),
                       .blockEntry,
                       .scalar(value: "12", style: .plain),
                       .blockEntry,
                       .tag(handle: "!", suffix: ""),
                       .scalar(value: "12", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-29-node-anchors
func testSpecExample6_29_node_anchors() throws {
    let input = "First occurrence: &anchor Value\nSecond occurrence: *anchor\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "First occurrence", style: .plain),
                       .value,
                       .anchor(anchor: "anchor"),
                       .scalar(value: "Value", style: .plain),
                       .key,
                       .scalar(value: "Second occurrence", style: .plain),
                       .value,
                       .alias(anchor: "anchor"),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-3-separation-spaces
func testSpecExample6_3_separation_spaces() throws {
    let input = "- foo:\t bar\n- - baz\n  -\tbaz\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .scalar(value: "bar", style: .plain),
                       .blockEnd,
                       .blockEntry,
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "baz", style: .plain),
                       .blockEntry,
                       .scalar(value: "baz", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-6-4-line-prefixes
func testSpecExample6_4_line_prefixes() throws {
    let input = "plain: text\n  lines\nquoted: \"text\n  \tlines\"\nblock: |\n  text\n   \tlines\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "plain", style: .plain),
                       .value,
                       .scalar(value: "text lines", style: .plain),
                       .key,
                       .scalar(value: "quoted", style: .plain),
                       .value,
                       .scalar(value: "text lines", style: .doubleQuoted),
                       .key,
                       .scalar(value: "block", style: .plain),
                       .value,
                       .scalar(value: "text\n \tlines\n", style: .literal),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-5-empty-lines
func testSpecExample6_5_empty_lines() throws {
    let input = "Folding:\n  \"Empty line\n   \t\n  as a line feed\"\nChomping: |\n  Clipped empty lines\n \n\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "Folding", style: .plain),
                       .value,
                       .scalar(value: "Empty line\nas a line feed", style: .doubleQuoted),
                       .key,
                       .scalar(value: "Chomping", style: .plain),
                       .value,
                       .scalar(value: "Clipped empty lines\n", style: .literal),
                       .blockEnd]
    )
}

// MARK: - spec-example-6-6-line-folding
func testSpecExample6_6_line_folding() throws {
    let input = ">-\n  trimmed\n  \n \n\n  as\n  space\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "trimmed\n\n\nas space", style: .folded)]
    )
}

// MARK: - spec-example-6-7-block-folding
func testSpecExample6_7_block_folding() throws {
    let input = ">\n  foo \n \n  \t bar\n\n  baz\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "foo \n\n\t bar\n\nbaz\n", style: .folded)]
    )
}

// MARK: - spec-example-6-8-flow-folding
func testSpecExample6_8_flow_folding() throws {
    let input = "\"\n  foo \n \n  \t bar\n\n  baz\n\"\n"
    // Trailing whitespace before a line break is folded, not content (DE56).
    XCTAssertEqual(try body(input),
                       [.scalar(value: " foo\nbar\nbaz ", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-6-9-separated-comment
func testSpecExample6_9_separated_comment() throws {
    let input = "key:    # Comment\n  value\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "key", style: .plain),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-7-1-alias-nodes
func testSpecExample7_1_alias_nodes() throws {
    let input = "First occurrence: &anchor Foo\nSecond occurrence: *anchor\nOverride anchor: &anchor Bar\nReuse anchor: *anchor\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "First occurrence", style: .plain),
                       .value,
                       .anchor(anchor: "anchor"),
                       .scalar(value: "Foo", style: .plain),
                       .key,
                       .scalar(value: "Second occurrence", style: .plain),
                       .value,
                       .alias(anchor: "anchor"),
                       .key,
                       .scalar(value: "Override anchor", style: .plain),
                       .value,
                       .anchor(anchor: "anchor"),
                       .scalar(value: "Bar", style: .plain),
                       .key,
                       .scalar(value: "Reuse anchor", style: .plain),
                       .value,
                       .alias(anchor: "anchor"),
                       .blockEnd]
    )
}

// MARK: - spec-example-7-10-plain-characters
func testSpecExample7_10_plain_characters() throws {
    let input = "# Outside flow collection:\n- ::vector\n- \": - ()\"\n- Up, up, and away!\n- -123\n- http://example.com/foo#bar\n# Inside flow collection:\n- [ ::vector,\n  \": - ()\",\n  \"Up, up and away!\",\n  -123,\n  http://example.com/foo#bar ]\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "::vector", style: .plain),
                       .blockEntry,
                       .scalar(value: ": - ()", style: .doubleQuoted),
                       .blockEntry,
                       .scalar(value: "Up, up, and away!", style: .plain),
                       .blockEntry,
                       .scalar(value: "-123", style: .plain),
                       .blockEntry,
                       .scalar(value: "http://example.com/foo#bar", style: .plain),
                       .blockEntry,
                       .flowSequenceStart,
                       .scalar(value: "::vector", style: .plain),
                       .flowEntry,
                       .scalar(value: ": - ()", style: .doubleQuoted),
                       .flowEntry,
                       .scalar(value: "Up, up and away!", style: .doubleQuoted),
                       .flowEntry,
                       .scalar(value: "-123", style: .plain),
                       .flowEntry,
                       .scalar(value: "http://example.com/foo#bar", style: .plain),
                       .flowSequenceEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-7-11-plain-implicit-keys
func testSpecExample7_11_plain_implicit_keys() throws {
    let input = "implicit block key : [\n  implicit flow key : value,\n ]\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "implicit block key", style: .plain),
                       .value,
                       .flowSequenceStart,
                       .key,
                       .scalar(value: "implicit flow key", style: .plain),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .flowEntry,
                       .flowSequenceEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-7-12-plain-lines
func testSpecExample7_12_plain_lines() throws {
    let input = "1st non-empty\n\n 2nd non-empty \n\t3rd non-empty\n"
    // The tab on the 3rd line is in the indentation region, so it is
    // foldable whitespace and the scalar continues (HS5T).
    XCTAssertEqual(try body(input),
                       [.scalar(value: "1st non-empty\n2nd non-empty 3rd non-empty", style: .plain)]
    )
}

// MARK: - spec-example-7-13-flow-sequence
func testSpecExample7_13_flow_sequence() throws {
    let input = "- [ one, two, ]\n- [three ,four]\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .flowSequenceStart,
                       .scalar(value: "one", style: .plain),
                       .flowEntry,
                       .scalar(value: "two", style: .plain),
                       .flowEntry,
                       .flowSequenceEnd,
                       .blockEntry,
                       .flowSequenceStart,
                       .scalar(value: "three", style: .plain),
                       .flowEntry,
                       .scalar(value: "four", style: .plain),
                       .flowSequenceEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-7-14-flow-sequence-entries
func testSpecExample7_14_flow_sequence_entries() throws {
    let input = "[\n\"double\n quoted\", 'single\n           quoted',\nplain\n text, [ nested ],\nsingle: pair,\n]\n"
    XCTAssertEqual(try body(input),
                       [.flowSequenceStart,
                       .scalar(value: "double quoted", style: .doubleQuoted),
                       .flowEntry,
                       .scalar(value: "single quoted", style: .singleQuoted),
                       .flowEntry,
                       .scalar(value: "plain text", style: .plain),
                       .flowEntry,
                       .flowSequenceStart,
                       .scalar(value: "nested", style: .plain),
                       .flowSequenceEnd,
                       .flowEntry,
                       .key,
                       .scalar(value: "single", style: .plain),
                       .value,
                       .scalar(value: "pair", style: .plain),
                       .flowEntry,
                       .flowSequenceEnd]
    )
}

// MARK: - spec-example-7-15-flow-mappings
func testSpecExample7_15_flow_mappings() throws {
    let input = "- { one : two , three: four , }\n- {five: six,seven : eight}\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .flowMappingStart,
                       .key,
                       .scalar(value: "one", style: .plain),
                       .value,
                       .scalar(value: "two", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "three", style: .plain),
                       .value,
                       .scalar(value: "four", style: .plain),
                       .flowEntry,
                       .flowMappingEnd,
                       .blockEntry,
                       .flowMappingStart,
                       .key,
                       .scalar(value: "five", style: .plain),
                       .value,
                       .scalar(value: "six", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "seven", style: .plain),
                       .value,
                       .scalar(value: "eight", style: .plain),
                       .flowMappingEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-7-16-flow-mapping-entries
func testSpecExample7_16_flow_mapping_entries() throws {
    let input = "{\n? explicit: entry,\nimplicit: entry,\n?\n}\n"
    XCTAssertEqual(try body(input),
                       [.flowMappingStart,
                       .key,
                       .scalar(value: "explicit", style: .plain),
                       .value,
                       .scalar(value: "entry", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "implicit", style: .plain),
                       .value,
                       .scalar(value: "entry", style: .plain),
                       .flowEntry,
                       .key,
                       .flowMappingEnd]
    )
}

// MARK: - spec-example-7-18-flow-mapping-adjacent-values
func testSpecExample7_18_flow_mapping_adjacent_values() throws {
    let input = "{\n\"adjacent\":value,\n\"readable\": value,\n\"empty\":\n}\n"
    // A `:` immediately after a closing quote is a value indicator, so
    // `"adjacent":value` is key `"adjacent"` with value `value` (C2DT oracle).
    XCTAssertEqual(try body(input),
                       [.flowMappingStart,
                       .key,
                       .scalar(value: "adjacent", style: .doubleQuoted),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "readable", style: .doubleQuoted),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .flowEntry,
                       .key,
                       .scalar(value: "empty", style: .doubleQuoted),
                       .value,
                       .flowMappingEnd]
    )
}

// MARK: - spec-example-7-19-single-pair-flow-mappings
func testSpecExample7_19_single_pair_flow_mappings() throws {
    let input = "[\nfoo: bar\n]\n"
    XCTAssertEqual(try body(input),
                       [.flowSequenceStart,
                       .key,
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .scalar(value: "bar", style: .plain),
                       .flowSequenceEnd]
    )
}

// MARK: - spec-example-7-2-empty-content
func testSpecExample7_2_empty_content() throws {
    let input = "{\n  foo : !!str,\n  !!str : bar,\n}\n"
    XCTAssertEqual(try body(input),
                       [.flowMappingStart,
                       .key,
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .tag(handle: "!!", suffix: "str"),
                       .flowEntry,
                       .key,
                       .tag(handle: "!!", suffix: "str"),
                       .value,
                       .scalar(value: "bar", style: .plain),
                       .flowEntry,
                       .flowMappingEnd]
    )
}

// MARK: - spec-example-7-20-single-pair-explicit-entry
func testSpecExample7_20_single_pair_explicit_entry() throws {
    let input = "[\n? foo\n bar : baz\n]\n"
    XCTAssertEqual(try body(input),
                       [.flowSequenceStart,
                       .key,
                       .scalar(value: "foo bar", style: .plain),
                       .value,
                       .scalar(value: "baz", style: .plain),
                       .flowSequenceEnd]
    )
}

// MARK: - spec-example-7-23-flow-content
func testSpecExample7_23_flow_content() throws {
    let input = "- [ a, b ]\n- { a: b }\n- \"a\"\n- 'b'\n- c\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .flowSequenceStart,
                       .scalar(value: "a", style: .plain),
                       .flowEntry,
                       .scalar(value: "b", style: .plain),
                       .flowSequenceEnd,
                       .blockEntry,
                       .flowMappingStart,
                       .key,
                       .scalar(value: "a", style: .plain),
                       .value,
                       .scalar(value: "b", style: .plain),
                       .flowMappingEnd,
                       .blockEntry,
                       .scalar(value: "a", style: .doubleQuoted),
                       .blockEntry,
                       .scalar(value: "b", style: .singleQuoted),
                       .blockEntry,
                       .scalar(value: "c", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-7-24-flow-nodes
func testSpecExample7_24_flow_nodes() throws {
    let input = "- !!str \"a\"\n- 'b'\n- &anchor \"c\"\n- *anchor\n- !!str\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .tag(handle: "!!", suffix: "str"),
                       .scalar(value: "a", style: .doubleQuoted),
                       .blockEntry,
                       .scalar(value: "b", style: .singleQuoted),
                       .blockEntry,
                       .anchor(anchor: "anchor"),
                       .scalar(value: "c", style: .doubleQuoted),
                       .blockEntry,
                       .alias(anchor: "anchor"),
                       .blockEntry,
                       .tag(handle: "!!", suffix: "str"),
                       .blockEnd]
    )
}

// MARK: - spec-example-7-3-completely-empty-flow-nodes
func testSpecExample7_3_completely_empty_flow_nodes() throws {
    let input = "{\n  ? foo :,\n  : bar,\n}\n"
    XCTAssertEqual(try body(input),
                       [.flowMappingStart,
                       .key,
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .flowEntry,
                       .value,
                       .scalar(value: "bar", style: .plain),
                       .flowEntry,
                       .flowMappingEnd]
    )
}

// MARK: - spec-example-7-4-double-quoted-implicit-keys
func testSpecExample7_4_double_quoted_implicit_keys() throws {
    let input = "\"implicit block key\" : [\n  \"implicit flow key\" : value,\n ]\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "implicit block key", style: .doubleQuoted),
                       .value,
                       .flowSequenceStart,
                       .key,
                       .scalar(value: "implicit flow key", style: .doubleQuoted),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .flowEntry,
                       .flowSequenceEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-7-5-double-quoted-line-breaks
func testSpecExample7_5_double_quoted_line_breaks() throws {
    let input = "\"folded \nto a space,\t\n \nto a line feed, or \t\\\n \\ \tnon-content\"\n"
    // Trailing whitespace before a line break is folded, not content (DE56).
    XCTAssertEqual(try body(input),
                       [.scalar(value: "folded to a space,\nto a line feed, or \t \tnon-content", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-7-6-double-quoted-lines
func testSpecExample7_6_double_quoted_lines() throws {
    let input = "\" 1st non-empty\n\n 2nd non-empty \n\t3rd non-empty \"\n"
    // Trailing whitespace before a line break is folded, not content (DE56).
    XCTAssertEqual(try body(input),
                       [.scalar(value: " 1st non-empty\n2nd non-empty 3rd non-empty ", style: .doubleQuoted)]
    )
}

// MARK: - spec-example-7-7-single-quoted-characters
func testSpecExample7_7_single_quoted_characters() throws {
    let input = "'here''s to \"quotes\"'\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "here's to \"quotes\"", style: .singleQuoted)]
    )
}

// MARK: - spec-example-7-8-single-quoted-implicit-keys
func testSpecExample7_8_single_quoted_implicit_keys() throws {
    let input = "'implicit block key' : [\n  'implicit flow key' : value,\n ]\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "implicit block key", style: .singleQuoted),
                       .value,
                       .flowSequenceStart,
                       .key,
                       .scalar(value: "implicit flow key", style: .singleQuoted),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .flowEntry,
                       .flowSequenceEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-7-9-single-quoted-lines
func testSpecExample7_9_single_quoted_lines() throws {
    let input = "' 1st non-empty\n\n 2nd non-empty \n\t3rd non-empty '\n"
    // Trailing whitespace before a line break is folded, not content (DE56).
    XCTAssertEqual(try body(input),
                       [.scalar(value: " 1st non-empty\n2nd non-empty 3rd non-empty ", style: .singleQuoted)]
    )
}

// MARK: - spec-example-8-1-block-scalar-header
func testSpecExample8_1_block_scalar_header() throws {
    let input = "- | # Empty header↓\n literal\n- >1 # Indentation indicator↓\n  folded\n- |+ # Chomping indicator↓\n keep\n\n- >1- # Both indicators↓\n  strip\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "literal\n", style: .literal),
                       .blockEntry,
                       .scalar(value: " folded\n", style: .folded),
                       .blockEntry,
                       .scalar(value: "keep\n\n", style: .literal),
                       .blockEntry,
                       .scalar(value: " strip", style: .folded),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-10-folded-lines-8-13-final-empty-lines
func testSpecExample8_10_folded_lines_8_13_final_empty_lines() throws {
    let input = ">\n\n folded\n line\n\n next\n line\n   * bullet\n\n   * list\n   * lines\n\n last\n line\n\n# Comment\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "\nfolded line\nnext line\n  * bullet\n\n  * list\n  * lines\n\nlast line\n", style: .folded)]
    )
}

// MARK: - spec-example-8-14-block-sequence
func testSpecExample8_14_block_sequence() throws {
    let input = "block sequence:\n  - one\n  - two : three\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "block sequence", style: .plain),
                       .value,
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "one", style: .plain),
                       .blockEntry,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "two", style: .plain),
                       .value,
                       .scalar(value: "three", style: .plain),
                       .blockEnd,
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-15-block-sequence-entry-types
func testSpecExample8_15_block_sequence_entry_types() throws {
    let input = "- # Empty\n- |\n block node\n- - one # Compact\n  - two # sequence\n- one: two # Compact mapping\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .blockEntry,
                       .scalar(value: "block node\n", style: .literal),
                       .blockEntry,
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "one", style: .plain),
                       .blockEntry,
                       .scalar(value: "two", style: .plain),
                       .blockEnd,
                       .blockEntry,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "one", style: .plain),
                       .value,
                       .scalar(value: "two", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-16-block-mappings
func testSpecExample8_16_block_mappings() throws {
    let input = "block mapping:\n key: value\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "block mapping", style: .plain),
                       .value,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "key", style: .plain),
                       .value,
                       .scalar(value: "value", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-17-explicit-block-mapping-entries
func testSpecExample8_17_explicit_block_mapping_entries() throws {
    let input = "? explicit key # Empty value\n? |\n  block key\n: - one # Explicit compact\n  - two # block value\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "explicit key", style: .plain),
                       .key,
                       .scalar(value: "block key\n", style: .literal),
                       .value,
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "one", style: .plain),
                       .blockEntry,
                       .scalar(value: "two", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-18-implicit-block-mapping-entries
func testSpecExample8_18_implicit_block_mapping_entries() throws {
    let input = "plain key: in-line value\n: # Both empty\n\"quoted key\":\n- entry\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "plain key", style: .plain),
                       .value,
                       .scalar(value: "in-line value", style: .plain),
                       .value,
                       .key,
                       .scalar(value: "quoted key", style: .doubleQuoted),
                       .value,
                       .blockEntry,
                       .scalar(value: "entry", style: .plain),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-19-compact-block-mappings
func testSpecExample8_19_compact_block_mappings() throws {
    let input = "- sun: yellow\n- ? earth: blue\n  : moon: white\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "sun", style: .plain),
                       .value,
                       .scalar(value: "yellow", style: .plain),
                       .blockEnd,
                       .blockEntry,
                       .blockMappingStart,
                       .key,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "earth", style: .plain),
                       .value,
                       .scalar(value: "blue", style: .plain),
                       .blockEnd,
                       .value,
                       .blockMappingStart,
                       .key,
                       .scalar(value: "moon", style: .plain),
                       .value,
                       .scalar(value: "white", style: .plain),
                       .blockEnd,
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-2-block-indentation-indicator
func testSpecExample8_2_block_indentation_indicator() throws {
    let input = "- |\n detected\n- >\n \n  \n  # detected\n- |1\n  explicit\n- >\n \t\n detected\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "detected\n", style: .literal),
                       .blockEntry,
                       .scalar(value: "\n\n# detected\n", style: .folded),
                       .blockEntry,
                       .scalar(value: " explicit\n", style: .literal),
                       .blockEntry,
                       .scalar(value: "\t\ndetected\n", style: .folded),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-20-block-node-types
func testSpecExample8_20_block_node_types() throws {
    let input = "-\n  \"flow in block\"\n- >\n Block scalar\n- !!map # Block collection\n  foo : bar\n"
    XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "flow in block", style: .doubleQuoted),
                       .blockEntry,
                       .scalar(value: "Block scalar\n", style: .folded),
                       .blockEntry,
                       .tag(handle: "!!", suffix: "map"),
                       .blockMappingStart,
                       .key,
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .scalar(value: "bar", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-21-block-scalar-nodes
func testSpecExample8_21_block_scalar_nodes() throws {
    let input = "literal: |2\n  value\nfolded:\n   !foo\n  >1\n value\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "literal", style: .plain),
                       .value,
                       .scalar(value: "value\n", style: .literal),
                       .key,
                       .scalar(value: "folded", style: .plain),
                       .value,
                       .tag(handle: "!", suffix: "foo"),
                       .scalar(value: "value\n", style: .folded),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-22-block-collection-nodes
func testSpecExample8_22_block_collection_nodes() throws {
    let input = "sequence: !!seq\n- entry\n- !!seq\n - nested\nmapping: !!map\n foo: bar\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "sequence", style: .plain),
                       .value,
                       .tag(handle: "!!", suffix: "seq"),
                       .blockEntry,
                       .scalar(value: "entry", style: .plain),
                       .blockEntry,
                       .tag(handle: "!!", suffix: "seq"),
                       .blockSequenceStart,
                       .blockEntry,
                       .scalar(value: "nested", style: .plain),
                       .blockEnd,
                       .key,
                       .scalar(value: "mapping", style: .plain),
                       .value,
                       .tag(handle: "!!", suffix: "map"),
                       .blockMappingStart,
                       .key,
                       .scalar(value: "foo", style: .plain),
                       .value,
                       .scalar(value: "bar", style: .plain),
                       .blockEnd,
                       .blockEnd]
    )
}

// MARK: - spec-example-8-4-chomping-final-line-break
func testSpecExample8_4_chomping_final_line_break() throws {
    let input = "strip: |-\n  text\nclip: |\n  text\nkeep: |+\n  text\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "strip", style: .plain),
                       .value,
                       .scalar(value: "text", style: .literal),
                       .key,
                       .scalar(value: "clip", style: .plain),
                       .value,
                       .scalar(value: "text\n", style: .literal),
                       .key,
                       .scalar(value: "keep", style: .plain),
                       .value,
                       .scalar(value: "text\n", style: .literal),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-5-chomping-trailing-lines
func testSpecExample8_5_chomping_trailing_lines() throws {
    let input = " # Strip\n  # Comments:\nstrip: |-\n  # text\n  \n # Clip\n  # comments:\n\nclip: |\n  # text\n \n # Keep\n  # comments:\n\nkeep: |+\n  # text\n\n # Trail\n  # comments.\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "strip", style: .plain),
                       .value,
                       .scalar(value: "# text", style: .literal),
                       .key,
                       .scalar(value: "clip", style: .plain),
                       .value,
                       .scalar(value: "# text\n", style: .literal),
                       .key,
                       .scalar(value: "keep", style: .plain),
                       .value,
                       .scalar(value: "# text\n\n", style: .literal),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-6-empty-scalar-chomping
func testSpecExample8_6_empty_scalar_chomping() throws {
    // Each block scalar has no non-blank content line, so each is empty;
    // the keep-chomped one keeps its single trailing blank line.
    let input = "strip: >-\n\nclip: >\n\nkeep: |+\n\n"
    XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                       .key,
                       .scalar(value: "strip", style: .plain),
                       .value,
                       .scalar(value: "", style: .folded),
                       .key,
                       .scalar(value: "clip", style: .plain),
                       .value,
                       .scalar(value: "", style: .folded),
                       .key,
                       .scalar(value: "keep", style: .plain),
                       .value,
                       .scalar(value: "\n", style: .literal),
                       .blockEnd]
    )
}

// MARK: - spec-example-8-7-literal-scalar
func testSpecExample8_7_literal_scalar() throws {
    let input = "|\n literal\n \ttext\n\n\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "literal\n\ttext\n", style: .literal)]
    )
}

// MARK: - spec-example-8-8-literal-content
func testSpecExample8_8_literal_content() throws {
    let input = "|\n \n  \n  literal\n   \n  \n  text\n\n # Comment\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "\n\nliteral\n \n\ntext\n", style: .literal)]
    )
}

// MARK: - spec-example-8-9-folded-scalar
func testSpecExample8_9_folded_scalar() throws {
    let input = ">\n folded\n text\n\n\n"
    XCTAssertEqual(try body(input),
                       [.scalar(value: "folded text\n", style: .folded)]
    )
}


}
