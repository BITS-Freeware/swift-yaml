import XCTest
@testable import YAML

/// Parser unit tests for the anchor/tag ordering on a node.
///
/// The scanner emits anchor and tag tokens in source order, so `!!str &a`
/// yields a tag token before the anchor token. The YAML spec allows both
/// orderings, so the parser must accept an anchor before a tag and a tag
/// before an anchor.
final class ParserTests: XCTestCase {

    /// Parse `input` into events (scanner + parser).
    private func events(_ input: String) throws -> [Event] {
        let scanner = try Scanner(input)
        let tokens = try scanner.all()
        return try Parser(tokens).parse()
    }

    private let strTag = "tag:yaml.org,2002:str"

    /// Anchor before tag (the long-standing ordering).
    func testAnchorBeforeTag() throws {
        let e = try events("&a !!str foo")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .scalar(style: .plain, value: "foo", anchor: "a", tag: strTag),
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// Tag before anchor (the ordering the scanner emits for `!!str &a`).
    func testTagBeforeAnchor() throws {
        let e = try events("!!str &a foo")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .scalar(style: .plain, value: "foo", anchor: "a", tag: strTag),
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// Tag and anchor on separate lines (the 9KAX shape).
    func testTagBeforeAnchorOnSeparateLines() throws {
        let e = try events("!!str\n&a\nfoo")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .scalar(style: .plain, value: "foo", anchor: "a", tag: strTag),
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// Tag before anchor on a sequence entry.
    func testTagBeforeAnchorInSequenceEntry() throws {
        let e = try events("- !!str &a foo")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .sequenceStart(flow: false, anchor: nil, tag: nil),
            .scalar(style: .plain, value: "foo", anchor: "a", tag: strTag),
            .sequenceEnd,
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// A bare anchor with no tag still yields a plain scalar.
    func testAnchorOnly() throws {
        let e = try events("&a foo")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .scalar(style: .plain, value: "foo", anchor: "a", tag: nil),
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// A bare tag with no anchor still yields a tagged scalar.
    func testTagOnly() throws {
        let e = try events("!!str foo")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .scalar(style: .plain, value: "foo", anchor: nil, tag: strTag),
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// A bare `?` (explicit key indicator with no key and no value) in a flow
    /// mapping yields an empty key and an empty value (DFF7).
    func testBareExplicitKeyInFlowMapping() throws {
        let e = try events("{\n? explicit: entry,\nimplicit: entry,\n?\n}\n")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: false),
            .mappingStart(flow: true, anchor: nil, tag: nil),
            .scalar(style: .plain, value: "explicit", anchor: nil, tag: nil),
            .scalar(style: .plain, value: "entry", anchor: nil, tag: nil),
            .scalar(style: .plain, value: "implicit", anchor: nil, tag: nil),
            .scalar(style: .plain, value: "entry", anchor: nil, tag: nil),
            .scalar(style: .plain, value: "", anchor: nil, tag: nil),
            .scalar(style: .plain, value: "", anchor: nil, tag: nil),
            .mappingEnd,
            .documentEnd(explicit: false),
            .streamEnd,
        ])
    }

    /// A scalar whose value contains a CRLF must render with the CR and LF
    /// escaped separately. Swift groups `\r\n` into a single grapheme cluster
    /// that equals neither `"\r"` nor `"\n"`, so a `Character`-based escape
    /// would append it verbatim and leave the CR/LF unescaped (G4RS).
    func testCRLFInScalarValueIsEscaped() {
        let e = Event.scalar(style: .doubleQuoted, value: "\r\n is \r\n", anchor: nil, tag: nil)
        XCTAssertEqual(e.line, "=VAL \"\\r\\n is \\r\\n")
    }

    /// A standalone LF (its own grapheme) is escaped too, and a CR is
    /// escaped on its own. The `test.event` format uses a single opening
    /// quote marker with no closing quote.
    func testStandaloneAndTrailingLineBreaksAreEscaped() {
        let e = Event.scalar(style: .doubleQuoted, value: "a\nb\rc", anchor: nil, tag: nil)
        XCTAssertEqual(e.line, "=VAL \"a\\nb\\rc")
    }

    /// Directives are scoped to a single document (spec 9.1): a second
    /// `%YAML` directive in a later document is legal, not a duplicate
    /// (W4TN). Before the per-document reset the parser rejected it.
    func testVersionDirectiveResetsPerDocument() throws {
        let e = try events("%YAML 1.2\n--- |\nfoo\n...\n%YAML 1.2\n---\n# Empty\n...\n")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: true),
            .scalar(style: .literal, value: "foo\n", anchor: nil, tag: nil),
            .documentEnd(explicit: true),
            .documentStart(explicit: true),
            .scalar(style: .plain, value: "", anchor: nil, tag: nil),
            .documentEnd(explicit: true),
            .streamEnd,
        ])
    }

    /// A block scalar stops at a document-end marker (`...`) at the block's
    /// indent; the marker is not consumed as scalar content (W4TN).
    func testBlockScalarStopsAtDocumentEndMarker() throws {
        let e = try events("--- |\nfoo\n...\n")
        XCTAssertEqual(e, [
            .streamStart,
            .documentStart(explicit: true),
            .scalar(style: .literal, value: "foo\n", anchor: nil, tag: nil),
            .documentEnd(explicit: true),
            .streamEnd,
        ])
    }
}
