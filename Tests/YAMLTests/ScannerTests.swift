import XCTest
@testable import YAML

/// M1: Scanner unit tests.
///
/// Covers every token kind and every scalar style, including the
/// specification's examples for chapters 5 (block collections), 6 (flow
/// collections), 7 (plain scalars) and 8 (quoted and block scalars).
final class ScannerTests: XCTestCase {

    // MARK: - Helpers

    /// Scan `input` and return the full token list (streamStart ... streamEnd).
    private func tokens(_ input: String) throws -> [Token] {
        try Scanner(input).all()
    }

    /// Scan `input` and return the tokens between streamStart and streamEnd.
    private func body(_ input: String) throws -> [Token] {
        let all = try tokens(input)
        XCTAssertEqual(all.first, .streamStart)
        XCTAssertEqual(all.last, .streamEnd)
        return Array(all.dropFirst().dropLast())
    }

    /// Assert that scanning `input` throws a `ScannerError`.
    private func assertError(_ input: String, file: StaticString = #filePath,
                             line: UInt = #line) {
        XCTAssertThrowsError(try tokens(input), file: file, line: line) { error in
            XCTAssertTrue(error is ScannerError,
                          "expected ScannerError, got \(type(of: error))")
        }
    }

    // MARK: - Stream start / end

    func testEmptyStream() throws {
        XCTAssertEqual(try tokens(""), [.streamStart, .streamEnd])
    }

    func testWhitespaceOnlyStream() throws {
        XCTAssertEqual(try tokens("   \n\t\n  "), [.streamStart, .streamEnd])
    }

    // MARK: - Plain scalars (chapter 7)

    func testPlainScalar() throws {
        XCTAssertEqual(try body("foo"), [.scalar(value: "foo", style: .plain)])
    }

    func testPlainScalarWithInternalSpaces() throws {
        XCTAssertEqual(try body("hello world"),
                       [.scalar(value: "hello world", style: .plain)])
    }

    func testPlainScalarTrailingSpaceTrimmed() throws {
        XCTAssertEqual(try body("foo   \n"),
                       [.scalar(value: "foo", style: .plain)])
    }

    func testPlainScalarTabInIndentationRegionIsFolded() throws {
        // A tab in the indentation region of a continuation line is
        // foldable whitespace, not content (NB6Z/UV7Q/HS5T). NB6Z's 4th
        // line is whitespace-only (a blank line), so the fold there is a
        // newline, not a space.
        XCTAssertEqual(try body("key:\n  value\n  with\n  \t\n  tabs\n"),
                       [.blockMappingStart,
                        .key,
                        .scalar(value: "key", style: .plain),
                        .value,
                        .scalar(value: "value with\ntabs", style: .plain),
                        .blockEnd])
    }

    func testPlainScalarStopsAtValueIndicator() throws {
        // `a: b` -> block mapping with key scalar, value indicator, value scalar.
        XCTAssertEqual(try body("a: b"),
                       [.blockMappingStart,
                        .key,
                        .scalar(value: "a", style: .plain),
                        .value,
                        .scalar(value: "b", style: .plain),
                        .blockEnd])
    }

    func testPlainScalarColonNotFollowedByBlankIsPartOfScalar() throws {
        // `a:b` is a single plain scalar (the `:` is not a value indicator).
        XCTAssertEqual(try body("a:b"),
                       [.scalar(value: "a:b", style: .plain)])
    }

    func testPlainScalarStopsAtComment() throws {
        // A `#` preceded by a blank ends a plain scalar.
        XCTAssertEqual(try body("foo # comment"),
                       [.scalar(value: "foo", style: .plain)])
    }

    func testPlainScalarHashNotPrecededByBlankIsPartOfScalar() throws {
        XCTAssertEqual(try body("foo#bar"),
                       [.scalar(value: "foo#bar", style: .plain)])
    }

    // MARK: - Single-quoted scalars (chapter 8)

    func testSingleQuotedScalar() throws {
        XCTAssertEqual(try body("'foo'"),
                       [.scalar(value: "foo", style: .singleQuoted)])
    }

    func testSingleQuotedEmpty() throws {
        XCTAssertEqual(try body("''"),
                       [.scalar(value: "", style: .singleQuoted)])
    }

    func testSingleQuotedEscapedQuote() throws {
        // `''` inside single quotes is an escaped quote.
        XCTAssertEqual(try body("'it''s'"),
                       [.scalar(value: "it's", style: .singleQuoted)])
    }

    func testSingleQuotedFoldsLineBreak() throws {
        // A single line break inside a quoted scalar folds to a space.
        XCTAssertEqual(try body("'a\nb'"),
                       [.scalar(value: "a b", style: .singleQuoted)])
    }

    func testSingleQuotedMultipleBreaksFoldToNewline() throws {
        XCTAssertEqual(try body("'a\n\nb'"),
                       [.scalar(value: "a\nb", style: .singleQuoted)])
    }

    func testUnterminatedSingleQuotedIsError() {
        assertError("'foo")
    }

    // MARK: - Double-quoted scalars (chapter 8)

    func testDoubleQuotedScalar() throws {
        XCTAssertEqual(try body("\"foo\""),
                       [.scalar(value: "foo", style: .doubleQuoted)])
    }

    func testDoubleQuotedEmpty() throws {
        XCTAssertEqual(try body("\"\""),
                       [.scalar(value: "", style: .doubleQuoted)])
    }

    func testDoubleQuotedEscapes() throws {
        // Every escape sequence from the spec.
        let input = "\"\\0\\a\\b\\t\\n\\v\\f\\r\\e\\ \\\"\\/\\\\\\N\\_\\L\\P\""
        let expected = "\0\u{07}\u{08}\t\n\u{0B}\u{0C}\r\u{1B} \"\u{2F}\\"
            + "\u{85}\u{A0}\u{2028}\u{2029}"
        XCTAssertEqual(try body(input),
                       [.scalar(value: expected, style: .doubleQuoted)])
    }

    func testDoubleQuotedHexEscapes() throws {
        XCTAssertEqual(try body("\"\\x41\\u0041\\U00000041\""),
                       [.scalar(value: "AAA", style: .doubleQuoted)])
    }

    func testDoubleQuotedFoldsLineBreak() throws {
        XCTAssertEqual(try body("\"a\nb\""),
                       [.scalar(value: "a b", style: .doubleQuoted)])
    }

    func testDoubleQuotedContinuationAtBlockIndentIsError() throws {
        // QB6E: a continuation line of a multi-line quoted scalar in block
        // context must be indented more than the current block indentation.
        // The mapping is at column 0 (indent 0), so a continuation at
        // column 0 is wrong.
        assertError("quoted: \"a\nb\nc\"")
    }

    func testDoubleQuotedContinuationIndentedPastBlockIndent() throws {
        // The same shape, but the continuation is indented past the block
        // indentation, so it is valid.
        XCTAssertEqual(try body("quoted: \"a\n  b\""),
                       [.blockMappingStart, .key,
                        .scalar(value: "quoted", style: .plain),
                        .value,
                        .scalar(value: "a b", style: .doubleQuoted),
                        .blockEnd])
    }

    func testDoubleQuotedTrailingWhitespaceBeforeBreakIsFolded() throws {
        // Trailing whitespace before a line break is folded, not content
        // (DE56): "2 trailing\t  \n    tab" -> "2 trailing\t tab".
        // The input contains a literal backslash-t (a YAML escape for tab).
        XCTAssertEqual(try body("\"2 trailing\\t  \n    tab\""),
                       [.scalar(value: "2 trailing\t tab", style: .doubleQuoted)])
    }

    func testSingleQuotedTrailingWhitespaceBeforeBreakIsFolded() throws {
        // Same rule for single-quoted scalars.
        XCTAssertEqual(try body("'a  \n  b'"),
                       [.scalar(value: "a b", style: .singleQuoted)])
    }

    func testUnterminatedDoubleQuotedIsError() {
        assertError("\"foo")
    }

    func testUnknownEscapeIsError() {
        assertError("\"\\q\"")
    }

    func testBadHexEscapeIsError() {
        assertError("\"\\xZZ\"")
    }

    // MARK: - Literal block scalars (chapter 8)

    func testLiteralBlockScalarClip() throws {
        // Default chomping is clip: a single trailing newline.
        let input = "|\n  a\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a\nb\n", style: .literal)])
    }

    func testLiteralBlockScalarStrip() throws {
        let input = "|-\n  a\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a\nb", style: .literal)])
    }

    func testLiteralBlockScalarKeep() throws {
        let input = "|+\n  a\n  b\n\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a\nb\n\n", style: .literal)])
    }

    func testLiteralBlockScalarKeepOnlyBlankLines() throws {
        // Keep chomping with no non-blank content line: the trailing blank
        // lines are the content.
        let input = "|+\n\n\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "\n\n", style: .literal)])
    }

    func testLiteralBlockScalarKeepTrailingWhitespaceLine() throws {
        // A whitespace-only line at EOF (no trailing line break) is still a
        // blank line of the block.
        let input = "|+\n   \n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "\n", style: .literal)])
        let input2 = "|+\n   "
        XCTAssertEqual(try body(input2),
                       [.scalar(value: "\n", style: .literal)])
    }

    func testContentlessBlockScalarEndsAtParentIndent() throws {
        // A block scalar with no non-blank content line must end at the first
        // non-blank line at or below the parent's indentation, so the
        // following mapping keys are not swallowed (K858).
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
                        .blockEnd])
    }

    func testLiteralBlockScalarPreservesBlankLines() throws {
        let input = "|\n  a\n\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a\n\nb\n", style: .literal)])
    }

    // MARK: - Folded block scalars (chapter 8)

    func testFoldedBlockScalarClip() throws {
        // Folded: adjacent lines join with a space.
        let input = ">\n  a\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a b\n", style: .folded)])
    }

    func testFoldedBlockScalarBlankLineBecomesNewline() throws {
        let input = ">\n  a\n\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a\nb\n", style: .folded)])
    }

    func testFoldedBlockScalarStrip() throws {
        let input = ">-\n  a\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a b", style: .folded)])
    }

    func testLiteralBlockScalarLeadingBlankLine() throws {
        // A blank line before the first content line of a detected-indent
        // block scalar is a leading line break of the scalar (R4YG).
        let input = "- |\n \n  a\n"
        XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                        .blockEntry,
                        .scalar(value: "\na\n", style: .literal),
                        .blockEnd])
    }

    func testFoldedBlockScalarLeadingBlankLine() throws {
        // Same rule for folded scalars (7T8X).
        let input = "- >\n \n  a\n"
        XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                        .blockEntry,
                        .scalar(value: "\na\n", style: .folded),
                        .blockEnd])
    }

    func testLiteralBlockScalarTrailingBlankLineAtEOF() throws {
        // A blank line indented beyond the block's indentation, at EOF with
        // no trailing line break, keeps its excess spaces as content (L24T/01).
        let input = "foo: |\n  x\n   "
        XCTAssertEqual(try body(input),
                       [.blockMappingStart,
                        .key,
                        .scalar(value: "foo", style: .plain),
                        .value,
                        .scalar(value: "x\n \n", style: .literal),
                        .blockEnd])
    }

    func testBlockScalarExplicitIndentationIndicator() throws {
        // Indentation indicator `2` means content is indented by 2.
        let input = "|2\n  a\n  b\n"
        XCTAssertEqual(try body(input),
                       [.scalar(value: "a\nb\n", style: .literal)])
    }

    func testBlockScalarExplicitIndicatorSmallerThanContent() throws {
        // With an explicit indentation indicator the block's indentation is
        // the parent's indentation (at least 0) plus the indicator. Here the
        // parent sits at column 2, so `|2` gives a block indentation of 4; the
        // content line at column 4 is content and the following key at column
        // 2 ends the block (4WA9).
        let input = "- aaa: |2\n    xxx\n  bbb: |\n    xxx\n"
        XCTAssertEqual(try body(input),
                       [.blockSequenceStart,
                        .blockEntry,
                        .blockMappingStart,
                        .key,
                        .scalar(value: "aaa", style: .plain),
                        .value,
                        .scalar(value: "xxx\n", style: .literal),
                        .key,
                        .scalar(value: "bbb", style: .plain),
                        .value,
                        .scalar(value: "xxx\n", style: .literal),
                        .blockEnd,
                        .blockEnd])
    }

    func testBlockScalarZeroIndentIsError() {
        assertError("|0\n  a\n")
    }

    // MARK: - Anchors and aliases (chapter 6)

    func testAnchor() throws {
        XCTAssertEqual(try body("&anchor foo"),
                       [.anchor(anchor: "anchor"),
                        .scalar(value: "foo", style: .plain)])
    }

    func testAlias() throws {
        XCTAssertEqual(try body("*anchor"),
                       [.alias(anchor: "anchor")])
    }

    func testAnchorNameIncludesColon() throws {
        // A `:` (and `?`) is part of the anchor name, not a terminator —
        // the name stops only at a blank, break, or flow indicator
        // (W5VH, Y2GN, 2SXE).
        XCTAssertEqual(try body("&a: foo"),
                       [.anchor(anchor: "a:"),
                        .scalar(value: "foo", style: .plain)])
        XCTAssertEqual(try body("&an:chor value"),
                       [.anchor(anchor: "an:chor"),
                        .scalar(value: "value", style: .plain)])
    }

    func testValueIndicatorAtStartOfLineInFlow() throws {
        // In flow context, a `:` at the start of a line is a value indicator
        // even when not followed by a blank/break/flow-indicator (5MUD, K3WX).
        XCTAssertEqual(try body("{ \"foo\"\n  :bar }"),
                       [.flowMappingStart,
                        .key,
                        .scalar(value: "foo", style: .doubleQuoted),
                        .value,
                        .scalar(value: "bar", style: .plain),
                        .flowMappingEnd])
        // A `:` mid-line (preceded by a non-blank) is NOT a value indicator
        // and stays part of a plain scalar (58MP, DBG4).
        XCTAssertEqual(try body("{x: :x}"),
                       [.flowMappingStart,
                        .key,
                        .scalar(value: "x", style: .plain),
                        .value,
                        .scalar(value: ":x", style: .plain),
                        .flowMappingEnd])
    }

    func testFlowCollectionAsKey() throws {
        // A flow collection used as a mapping key: the whole collection is the
        // key, so its value indicator must be scanned even though the scanner
        // is inside the collection when the key is saved (LX3P).
        XCTAssertEqual(try body("[flow]: block"),
                       [.blockMappingStart,
                        .key,
                        .flowSequenceStart,
                        .scalar(value: "flow", style: .plain),
                        .flowSequenceEnd,
                        .value,
                        .scalar(value: "block", style: .plain),
                        .blockEnd])
    }

    func testValueIndicatorAfterClosingQuoteInFlow() throws {
        // In flow context, a `:` immediately preceded by a closing quote is a
        // value indicator: a plain scalar cannot end with a quote, so the `:`
        // is a separator (9MMW, 5T43, C2DT).
        XCTAssertEqual(try body("- [ \"JSON like\":adjacent ]"),
                       [.blockSequenceStart,
                        .blockEntry,
                        .flowSequenceStart,
                        .key,
                        .scalar(value: "JSON like", style: .doubleQuoted),
                        .value,
                        .scalar(value: "adjacent", style: .plain),
                        .flowSequenceEnd,
                        .blockEnd])
        // A `:` preceded by a flow indicator is also a value indicator
        // (9MMW: `{JSON: like}:adjacent`).
        XCTAssertEqual(try body("- [ {JSON: like}:adjacent ]"),
                       [.blockSequenceStart,
                        .blockEntry,
                        .flowSequenceStart,
                        .key,
                        .flowMappingStart,
                        .key,
                        .scalar(value: "JSON", style: .plain),
                        .value,
                        .scalar(value: "like", style: .plain),
                        .flowMappingEnd,
                        .value,
                        .scalar(value: "adjacent", style: .plain),
                        .flowSequenceEnd,
                        .blockEnd])
        // A `:` preceded by `:` is NOT a value indicator and stays part of a
        // plain scalar (5T43: `"key"::value` → key `"key"`, value `:value`).
        XCTAssertEqual(try body("- { \"key\"::value }"),
                       [.blockSequenceStart,
                        .blockEntry,
                        .flowMappingStart,
                        .key,
                        .scalar(value: "key", style: .doubleQuoted),
                        .value,
                        .scalar(value: ":value", style: .plain),
                        .flowMappingEnd,
                        .blockEnd])
    }

    func testEmptyAnchorIsError() {
        assertError("& foo")
    }

    func testEmptyAliasIsError() {
        assertError("* foo")
    }

    // MARK: - Tags (chapter 6)

    func testTagSuffix() throws {
        XCTAssertEqual(try body("!tag foo"),
                       [.tag(handle: "!", suffix: "tag"),
                        .scalar(value: "foo", style: .plain)])
    }

    func testTagHandleAndSuffix() throws {
        // `!e!foo` -> handle `!e!`, suffix `foo`.
        XCTAssertEqual(try body("!e!foo"),
                       [.tag(handle: "!e!", suffix: "foo")])
    }

    func testVerbatimTag() throws {
        XCTAssertEqual(try body("!<tag:example.com,2000:foo>"),
                       [.tag(handle: nil, suffix: "tag:example.com,2000:foo")])
    }

    func testTagBodyStopsAtFlowIndicatorInFlowContext() throws {
        // In flow context the tag body stops at a comma, so `!!str,` is a tag
        // followed by a flow entry (not a tag whose suffix is `str,`).
        XCTAssertEqual(try body("{!!str, x}"),
                       [.flowMappingStart,
                        .tag(handle: "!!", suffix: "str"),
                        .flowEntry,
                        .scalar(value: "x", style: .plain),
                        .flowMappingEnd])
    }

    func testTagAsFlowKeyStopsAtFlowIndicator() throws {
        // A tag used as a flow-mapping key (space before the colon): the body
        // stops at the comma, so the key is the tag and the value follows.
        XCTAssertEqual(try body("{!!str : bar}"),
                       [.flowMappingStart,
                        .key,
                        .tag(handle: "!!", suffix: "str"),
                        .value,
                        .scalar(value: "bar", style: .plain),
                        .flowMappingEnd])
    }

    func testTagSuffixCommaInBlockContextIsRejected() throws {
        // U99R: a comma is not a valid URI character, so a non-verbatim tag
        // suffix containing one is rejected even in block context, where the
        // body is not terminated by flow indicators.
        assertError("!!str,2001 foo\n")
    }

    func testTagSuffixWithNonUriCharacterIsRejected() throws {
        // LHL4: a tag suffix containing `{`/`}` is not a valid URI, so
        // scanning must fail rather than produce a tag token.
        assertError("---\n!invalid{}tag scalar\n")
        // A suffix with a single non-URI character is rejected too.
        assertError("!foo{bar\n")
        // A comma is not a URI character either (U99R).
        assertError("!!str, xxx\n")
        // A valid suffix with only URI characters still parses.
        XCTAssertEqual(try body("!foo/bar baz"),
                       [.tag(handle: "!", suffix: "foo/bar"),
                        .scalar(value: "baz", style: .plain)])
    }

    // MARK: - Flow collections (chapter 6)

    func testFlowSequence() throws {
        XCTAssertEqual(try body("[a, b]"),
                       [.flowSequenceStart,
                        .scalar(value: "a", style: .plain),
                        .flowEntry,
                        .scalar(value: "b", style: .plain),
                        .flowSequenceEnd])
    }

    func testFlowMapping() throws {
        XCTAssertEqual(try body("{a: b}"),
                       [.flowMappingStart,
                        .key,
                        .scalar(value: "a", style: .plain),
                        .value,
                        .scalar(value: "b", style: .plain),
                        .flowMappingEnd])
    }

    func testNestedFlowCollections() throws {
        XCTAssertEqual(try body("[{a: 1}, [2]]"),
                       [.flowSequenceStart,
                        .flowMappingStart,
                        .key,
                        .scalar(value: "a", style: .plain),
                        .value,
                        .scalar(value: "1", style: .plain),
                        .flowMappingEnd,
                        .flowEntry,
                        .flowSequenceStart,
                        .scalar(value: "2", style: .plain),
                        .flowSequenceEnd,
                        .flowSequenceEnd])
    }

    func testFlowScalarStopsAtFlowIndicator() throws {
        // A plain scalar in flow context ends at `,`, `[`, `]`, `{`, `}`.
        XCTAssertEqual(try body("[a,b]"),
                       [.flowSequenceStart,
                        .scalar(value: "a", style: .plain),
                        .flowEntry,
                        .scalar(value: "b", style: .plain),
                        .flowSequenceEnd])
    }

    // MARK: - Block collections (chapter 5)

    func testBlockSequence() throws {
        XCTAssertEqual(try body("- a\n- b"),
                       [.blockSequenceStart,
                        .blockEntry,
                        .scalar(value: "a", style: .plain),
                        .blockEntry,
                        .scalar(value: "b", style: .plain),
                        .blockEnd])
    }

    func testBlockMapping() throws {
        XCTAssertEqual(try body("a: 1\nb: 2"),
                       [.blockMappingStart,
                        .key,
                        .scalar(value: "a", style: .plain),
                        .value,
                        .scalar(value: "1", style: .plain),
                        .key,
                        .scalar(value: "b", style: .plain),
                        .value,
                        .scalar(value: "2", style: .plain),
                        .blockEnd])
    }

    func testBlockSequenceDashNotFollowedByBlankIsPlainScalar() throws {
        // `-a` is a plain scalar, not a block entry.
        XCTAssertEqual(try body("-a"),
                       [.scalar(value: "-a", style: .plain)])
    }

    func testKeyIndicator() throws {
        XCTAssertEqual(try body("? key"),
                       [.blockMappingStart, .key, .scalar(value: "key", style: .plain), .blockEnd])
    }

    // MARK: - Document markers

    func testDocumentStart() throws {
        XCTAssertEqual(try body("---\nfoo"),
                       [.documentStart, .scalar(value: "foo", style: .plain)])
    }

    func testDocumentEnd() throws {
        XCTAssertEqual(try body("foo\n..."),
                       [.scalar(value: "foo", style: .plain), .documentEnd])
    }

    func testDocumentStartEnd() throws {
        XCTAssertEqual(try body("---\nfoo\n..."),
                       [.documentStart,
                        .scalar(value: "foo", style: .plain),
                        .documentEnd])
    }

    // MARK: - Directives

    func testVersionDirective() throws {
        XCTAssertEqual(try body("%YAML 1.2\nfoo"),
                       [.versionDirective(major: 1, minor: 2),
                        .scalar(value: "foo", style: .plain)])
    }

    func testTagDirective() throws {
        XCTAssertEqual(try body("%TAG ! tag:example.com,2000:\nfoo"),
                       [.tagDirective(handle: "!", prefix: "tag:example.com,2000:"),
                        .scalar(value: "foo", style: .plain)])
    }

    func testUnknownDirectiveIsIgnored() throws {
        // Reserved or unknown directives are ignored with a warning
        // (spec 6.13); they emit no token and do not stop parsing.
        XCTAssertEqual(try body("%FOO bar\nfoo"),
                       [.scalar(value: "foo", style: .plain)])
    }

    func testBadVersionDirectiveIsError() {
        assertError("%YAML 1\n")
    }

    // MARK: - Comments

    func testCommentIsSkipped() throws {
        XCTAssertEqual(try body("# a comment\nfoo"),
                       [.scalar(value: "foo", style: .plain)])
    }

    func testCommentBetweenTokens() throws {
        XCTAssertEqual(try body("foo # comment\nbar"),
                       [.scalar(value: "foo", style: .plain),
                        .scalar(value: "bar", style: .plain)])
    }

    // MARK: - Errors carry position

    func testErrorCarriesPosition() throws {
        // Unterminated single-quoted scalar starting at line 2, column 3.
        // The `:` value indicator ends the first node, so the quoted scalar
        // on the next line is a fresh node and must be terminated.
        let input = "x:\n  'foo"
        XCTAssertThrowsError(try tokens(input)) { error in
            guard let e = error as? ScannerError else {
                return XCTFail("expected ScannerError")
            }
            XCTAssertEqual(e.line, 2)
            XCTAssertEqual(e.column, 3)
        }
    }
}
