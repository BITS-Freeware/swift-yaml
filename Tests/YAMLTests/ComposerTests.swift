import XCTest
@testable import YAML

/// Composer and resolver unit tests for M3: the alias and depth limits,
/// the Core/JSON/Failsafe resolution tables, and the public `YAML.load`
/// API.
final class ComposerTests: XCTestCase {

    // MARK: - Helpers

    /// Compose `input` under `schema` with the given limits.
    private func compose(
        _ input: String,
        schema: Schema = .core,
        limits: ComposerLimits = .default
    ) throws -> Value {
        let scanner = try Scanner(input)
        let tokens = try scanner.all()
        let events = try Parser(tokens).parse()
        return try Composer(events, schema: schema, limits: limits).composeSingle()
    }

    /// Compose and expect a `CompositionError`.
    private func assertCompositionError(
        _ input: String,
        schema: Schema = .core,
        limits: ComposerLimits = .default,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try compose(input, schema: schema, limits: limits)
            XCTFail("expected a composition error, got a value", file: file, line: line)
        } catch is CompositionError {
            // expected
        } catch {
            XCTFail("expected CompositionError, got \(error)", file: file, line: line)
        }
    }

    // MARK: - Alias limit (billion laughs)

    /// The classic "billion laughs" YAML bomb: each level aliases the
    /// previous one ten times, so the expansion grows exponentially
    /// (10, 110, 1110, 11110 alias nodes per level).
    private let laughs = """
    a: &a [x, x, x, x, x, x, x, x, x, x]
    b: &b [*a, *a, *a, *a, *a, *a, *a, *a, *a, *a]
    c: &c [*b, *b, *b, *b, *b, *b, *b, *b, *b, *b]
    d: &d [*c, *c, *c, *c, *c, *c, *c, *c, *c, *c]
    """

    /// Within the limit, the document composes to the full expansion.
    func testBillionLaughsWithinLimit() throws {
        let value = try compose(laughs, limits: .init(maxDepth: 100, maxAliasNodes: 20_000))
        guard case .mapping(let entries) = value else {
            return XCTFail("expected a mapping")
        }
        // Four keys, each a sequence of ten elements.
        XCTAssertEqual(entries.count, 4)
        for entry in entries {
            guard case .sequence(let elements) = entry.value else {
                return XCTFail("expected a sequence for \(entry.key)")
            }
            XCTAssertEqual(elements.count, 10)
        }
    }

    /// Above the limit, the document fails instead of expanding.
    func testBillionLaughsExceedsLimit() {
        assertCompositionError(laughs, limits: .init(maxDepth: 100, maxAliasNodes: 1_000))
    }

    // MARK: - Depth limit

    /// A sequence nested deeper than the limit fails.
    func testDepthLimit() {
        // Nest depth 12; the limit of 10 must trip.
        let deep = "[[[[[[[[[[[[1]]]]]]]]]]]]"
        assertCompositionError(deep, limits: .init(maxDepth: 10, maxAliasNodes: 100))
    }

    /// The same document within the limit composes.
    func testDepthWithinLimit() throws {
        let deep = "[[[[[[[[[[[[1]]]]]]]]]]]]"
        _ = try compose(deep, limits: .init(maxDepth: 12, maxAliasNodes: 100))
    }

    // MARK: - Core schema resolution table

    func testCoreNull() {
        for s in ["~", "null", "Null", "NULL", ""] {
            XCTAssertEqual(Resolver.resolve(s, schema: .core), .null, "core null: \(s)")
        }
    }

    func testCoreBool() {
        for s in ["true", "True", "TRUE"] {
            XCTAssertEqual(Resolver.resolve(s, schema: .core), .bool(true), "core true: \(s)")
        }
        for s in ["false", "False", "FALSE"] {
            XCTAssertEqual(Resolver.resolve(s, schema: .core), .bool(false), "core false: \(s)")
        }
    }

    func testCoreInt() {
        XCTAssertEqual(Resolver.resolve("42", schema: .core), .int(42))
        XCTAssertEqual(Resolver.resolve("-42", schema: .core), .int(-42))
        XCTAssertEqual(Resolver.resolve("+42", schema: .core), .int(42))
        XCTAssertEqual(Resolver.resolve("0o17", schema: .core), .int(15))
        XCTAssertEqual(Resolver.resolve("-0o17", schema: .core), .int(-15))
        XCTAssertEqual(Resolver.resolve("0xFF", schema: .core), .int(255))
        XCTAssertEqual(Resolver.resolve("-0xFF", schema: .core), .int(-255))
    }

    func testCoreFloat() {
        XCTAssertEqual(Resolver.resolve("1.5", schema: .core), .float(1.5))
        XCTAssertEqual(Resolver.resolve("-1.5", schema: .core), .float(-1.5))
        XCTAssertEqual(Resolver.resolve("1e3", schema: .core), .float(1000))
        XCTAssertEqual(Resolver.resolve(".inf", schema: .core), .float(.infinity))
        XCTAssertEqual(Resolver.resolve("-.inf", schema: .core), .float(-.infinity))
        XCTAssertEqual(Resolver.resolve(".nan", schema: .core), .float(.nan))
    }

    func testCoreString() {
        for s in ["hello", "1.2.3", "0x", "0o", "1e", "yes", "no", "on", "off"] {
            XCTAssertEqual(Resolver.resolve(s, schema: .core), .string(s), "core str: \(s)")
        }
    }

    // MARK: - JSON schema resolution table

    func testJSON() {
        XCTAssertEqual(Resolver.resolve("null", schema: .json), .null)
        XCTAssertEqual(Resolver.resolve("true", schema: .json), .bool(true))
        XCTAssertEqual(Resolver.resolve("false", schema: .json), .bool(false))
        XCTAssertEqual(Resolver.resolve("42", schema: .json), .int(42))
        XCTAssertEqual(Resolver.resolve("-42", schema: .json), .int(-42))
        XCTAssertEqual(Resolver.resolve("1.5", schema: .json), .float(1.5))
        // JSON has no octal, hex, .inf, or .nan: these stay strings.
        XCTAssertEqual(Resolver.resolve("0o17", schema: .json), .string("0o17"))
        XCTAssertEqual(Resolver.resolve("0xFF", schema: .json), .string("0xFF"))
        XCTAssertEqual(Resolver.resolve(".inf", schema: .json), .string(".inf"))
        XCTAssertEqual(Resolver.resolve(".nan", schema: .json), .string(".nan"))
        XCTAssertEqual(Resolver.resolve("~", schema: .json), .string("~"))
        XCTAssertEqual(Resolver.resolve("True", schema: .json), .string("True"))
    }

    // MARK: - Failsafe schema resolution table

    func testFailsafe() {
        for s in ["~", "null", "true", "false", "42", "1.5", "0xFF", "hello"] {
            XCTAssertEqual(Resolver.resolve(s, schema: .failsafe), .string(s), "failsafe: \(s)")
        }
    }

    // MARK: - Explicit tag forces the type

    /// A Core tag forces the type even when the text would resolve
    /// differently.
    func testExplicitTagForcesType() throws {
        XCTAssertEqual(try compose("!!int 12"), .int(12))
        XCTAssertEqual(try compose("!!str 12"), .string("12"))
        XCTAssertEqual(try compose("!!bool true"), .bool(true))
        XCTAssertEqual(try compose("!!null 0"), .null)
        // `yes` is not a Core bool (YAML 1.1 only), so `!!bool yes`
        // stays a string.
        XCTAssertEqual(try compose("!!bool yes"), .string("yes"))
    }

    /// A non-Core tag cannot be resolved, so the value stays a string.
    func testNonCoreTagIsString() throws {
        XCTAssertEqual(try compose("! 12"), .string("12"))
        XCTAssertEqual(try compose("!local 12"), .string("12"))
    }

    /// A quoted or block scalar with no tag is always a string.
    func testQuotedScalarIsString() throws {
        XCTAssertEqual(try compose("\"12\""), .string("12"))
        XCTAssertEqual(try compose("'12'"), .string("12"))
        XCTAssertEqual(try compose("|1-"), .string(""))
        XCTAssertEqual(try compose(">-"), .string(""))
    }

    // MARK: - Anchors and aliases

    /// An alias shares the anchored node's value.
    func testAliasSharesValue() throws {
        let value = try compose("a: &x 1\nb: *x")
        XCTAssertEqual(value, .mapping([
            .init(key: .string("a"), value: .int(1)),
            .init(key: .string("b"), value: .int(1)),
        ]))
    }

    /// A re-anchored name overrides the earlier anchor for later aliases.
    func testReanchorOverrides() throws {
        let value = try compose("a: &x 1\nb: &x 2\nc: *x")
        XCTAssertEqual(value, .mapping([
            .init(key: .string("a"), value: .int(1)),
            .init(key: .string("b"), value: .int(2)),
            .init(key: .string("c"), value: .int(2)),
        ]))
    }

    /// An unknown alias is an error.
    func testUnknownAlias() {
        assertCompositionError("a: *nope")
    }

    // MARK: - Duplicate keys

    /// A mapping with a duplicate key is an error.
    func testDuplicateKey() {
        assertCompositionError("a: 1\na: 2")
    }

    // MARK: - Public API

    func testYAMLLoad() throws {
        XCTAssertEqual(try YAML.load("a: 1"), .mapping([
            .init(key: .string("a"), value: .int(1)),
        ]))
    }

    func testYAMLLoadAll() throws {
        let values = try YAML.loadAll("a: 1\n---\nb: 2")
        XCTAssertEqual(values.count, 2)
        XCTAssertEqual(values[0], .mapping([.init(key: .string("a"), value: .int(1))]))
        XCTAssertEqual(values[1], .mapping([.init(key: .string("b"), value: .int(2))]))
    }

    /// An empty stream loads to no documents.
    func testYAMLLoadAllEmpty() throws {
        XCTAssertEqual(try YAML.loadAll(""), [])
    }
}
