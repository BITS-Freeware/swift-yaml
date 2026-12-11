import XCTest
import Foundation
@testable import YAML

// MARK: - Models

private struct ScalarModel: Codable, Equatable {
    var b: Bool
    var s: String
    var i: Int
    var d: Double
    var f: Float
    var i8: Int8
    var i16: Int16
    var i32: Int32
    var i64: Int64
    var u: UInt
    var u8: UInt8
    var u16: UInt16
    var u32: UInt32
    var u64: UInt64
}

private struct Inner: Codable, Equatable {
    var name: String
    var count: Int
}

private struct NestedModel: Codable, Equatable {
    var title: String
    var flag: Bool
    var ratio: Double
    var tags: [String]
    var inner: Inner
    var map: [String: Int]
}

private struct OptionalModel: Codable, Equatable {
    var present: String?
    var absent: Int?
}

private enum Color: String, Codable, Equatable {
    case red, green, blue
}

private enum Shape: Codable, Equatable {
    case circle
    case rect(width: Int, height: Int)
}

private struct EnumModel: Codable, Equatable {
    var color: Color
    var shape: Shape
}

private struct DateModel: Codable, Equatable {
    var when: Date
}

private struct DataModel: Codable, Equatable {
    var blob: Data
}

private struct FloatModel: Codable, Equatable {
    var v: Double
}

private struct KeyModel: Codable, Equatable {
    var firstName: String
    var lastName: String
}

private struct NeedsKey: Codable, Equatable {
    var missing: String
}

/// A custom `Decodable` whose `init(from:)` calls the generic
/// `singleValueContainer().decode(T.self)`, which is the path that throws
/// `.valueNotFound` for a null value (primitives use lenient overloads).
private struct NullWrapper: Decodable {
    var inner: Inner
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        inner = try c.decode(Inner.self)
    }
}

private struct TopModel: Codable, Equatable {
    var scalars: ScalarModel
    var nested: NestedModel
    var optionals: OptionalModel
    var enums: EnumModel
    var dates: DateModel
    var data: DataModel
    var floats: FloatModel
    var keys: KeyModel
}

// MARK: - Helpers

private func decodeAndEqual<T: Codable & Equatable>(
    _ type: T.Type,
    _ value: T,
    enc: YAMLEncoder = YAMLEncoder(),
    dec: YAMLDecoder = YAMLDecoder()
) throws {
    let yaml = try enc.encode(value)
    let back = try dec.decode(T.self, from: yaml)
    XCTAssertEqual(back, value, "round-trip mismatch; yaml was:\n\(yaml)")
}

private func assertDecodingError(
    _ reason: YAMLDecodingError.Reason,
    at path: [String],
    _ block: () throws -> Void
) throws {
    do {
        try block()
        XCTFail("expected a decoding error, but none was thrown")
    } catch let e as YAMLDecodingError {
        XCTAssertEqual(e.reason, reason, "unexpected reason: \(e.reason)")
        XCTAssertEqual(e.codingPath, path, "unexpected codingPath: \(e.codingPath)")
    }
}

// MARK: - Tests

final class CodableTests: XCTestCase {

    // MARK: Scalars

    func testScalarRoundTrip() throws {
        let m = ScalarModel(
            b: true, s: "hello", i: 42, d: 1.5, f: 1.5,
            i8: -5, i16: -300, i32: -70000, i64: -9000000000,
            u: 42, u8: 200, u16: 60000, u32: 4000000000, u64: 18000000000000
        )
        try decodeAndEqual(ScalarModel.self, m)
    }

    func testDoubleRoundTrip() throws {
        let m = FloatModel(v: 2.0)
        try decodeAndEqual(FloatModel.self, m)
    }

    // MARK: Nested

    func testNestedRoundTrip() throws {
        let m = NestedModel(
            title: "hello", flag: true, ratio: 1.5, tags: ["a", "b"],
            inner: Inner(name: "corey", count: 3), map: ["x": 1, "y": 2]
        )
        try decodeAndEqual(NestedModel.self, m)
    }

    // MARK: Optionals

    func testOptionalPresent() throws {
        let m = OptionalModel(present: "here", absent: 7)
        try decodeAndEqual(OptionalModel.self, m)
    }

    func testOptionalNil() throws {
        let m = OptionalModel(present: nil, absent: nil)
        try decodeAndEqual(OptionalModel.self, m)
    }

    // MARK: Arrays and dictionaries

    func testArrayRoundTrip() throws {
        let m = NestedModel(
            title: "t", flag: false, ratio: 0, tags: ["a", "b", "c"],
            inner: Inner(name: "n", count: 0), map: [:]
        )
        try decodeAndEqual(NestedModel.self, m)
    }

    func testDictionaryRoundTrip() throws {
        let m = NestedModel(
            title: "t", flag: false, ratio: 0, tags: [],
            inner: Inner(name: "n", count: 0), map: ["a": 1, "b": 2, "c": 3]
        )
        try decodeAndEqual(NestedModel.self, m)
    }

    func testEmptyCollections() throws {
        let m = NestedModel(
            title: "t", flag: false, ratio: 0, tags: [],
            inner: Inner(name: "n", count: 0), map: [:]
        )
        try decodeAndEqual(NestedModel.self, m)
    }

    // MARK: Enums

    func testRawValueEnumRoundTrip() throws {
        let m = EnumModel(color: .green, shape: .circle)
        try decodeAndEqual(EnumModel.self, m)
    }

    func testAssociatedValueEnumRoundTrip() throws {
        let m = EnumModel(color: .blue, shape: .rect(width: 3, height: 4))
        try decodeAndEqual(EnumModel.self, m)
    }

    // MARK: Date strategies

    func testDateSecondsSince1970() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let m = DateModel(when: date)
        let enc = YAMLEncoder(dateEncodingStrategy: .secondsSince1970)
        let dec = YAMLDecoder(dateDecodingStrategy: .secondsSince1970)
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("1700000000.0"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DateModel.self, from: yaml)
        XCTAssertEqual(back.when.timeIntervalSince1970, 1_700_000_000, accuracy: 0.001)
    }

    func testDateMillisecondsSince1970() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let m = DateModel(when: date)
        let enc = YAMLEncoder(dateEncodingStrategy: .millisecondsSince1970)
        let dec = YAMLDecoder(dateDecodingStrategy: .millisecondsSince1970)
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("1700000000000.0"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DateModel.self, from: yaml)
        XCTAssertEqual(back.when.timeIntervalSince1970, 1_700_000_000, accuracy: 0.001)
    }

    func testDateISO8601() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let m = DateModel(when: date)
        let enc = YAMLEncoder(dateEncodingStrategy: .iso8601)
        let dec = YAMLDecoder(dateDecodingStrategy: .iso8601)
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("2023-11-14"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DateModel.self, from: yaml)
        XCTAssertEqual(back.when.timeIntervalSince1970, 1_700_000_000, accuracy: 0.001)
    }

    func testDateDeferredToDate() throws {
        let date = Date(timeIntervalSinceReferenceDate: 721_692_800)
        let m = DateModel(when: date)
        let enc = YAMLEncoder(dateEncodingStrategy: .deferredToDate)
        let dec = YAMLDecoder(dateDecodingStrategy: .deferredToDate)
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("721692800.0"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DateModel.self, from: yaml)
        XCTAssertEqual(back.when.timeIntervalSinceReferenceDate, 721_692_800, accuracy: 0.001)
    }

    func testDateFormatted() throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let m = DateModel(when: date)
        let enc = YAMLEncoder(dateEncodingStrategy: .formatted(formatter))
        let dec = YAMLDecoder(dateDecodingStrategy: .formatted(formatter))
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("2023-11-14"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DateModel.self, from: yaml)
        XCTAssertEqual(back.when.timeIntervalSince1970, 1_700_000_000, accuracy: 86_400)
    }

    func testDateCustom() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let m = DateModel(when: date)
        let enc = YAMLEncoder(dateEncodingStrategy: .custom { _ in "custom-date" })
        let dec = YAMLDecoder(dateDecodingStrategy: .custom { _ in date })
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("custom-date"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DateModel.self, from: yaml)
        XCTAssertEqual(back.when, date)
    }

    // MARK: Data strategies

    func testDataBase64() throws {
        let data = Data([0x00, 0x01, 0x02, 0xFF])
        let m = DataModel(blob: data)
        let enc = YAMLEncoder(dataEncodingStrategy: .base64)
        let dec = YAMLDecoder(dataDecodingStrategy: .base64)
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("AAEC/w=="), "yaml was:\n\(yaml)")
        let back = try dec.decode(DataModel.self, from: yaml)
        XCTAssertEqual(back.blob, data)
    }

    func testDataCustom() throws {
        let data = Data([0x00, 0x01, 0x02, 0xFF])
        let m = DataModel(blob: data)
        let enc = YAMLEncoder(dataEncodingStrategy: .custom { $0.hexEncodedString() })
        let dec = YAMLDecoder(dataDecodingStrategy: .custom { s in
            guard let d = Data(hexString: s) else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: [], debugDescription: "bad hex: \(s)")
                )
            }
            return d
        })
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("000102ff"), "yaml was:\n\(yaml)")
        let back = try dec.decode(DataModel.self, from: yaml)
        XCTAssertEqual(back.blob, data)
    }

    // MARK: Non-conforming floats

    func testFloatThrow() throws {
        let enc = YAMLEncoder(nonConformingFloatEncodingStrategy: .throw)
        for v in [Double.infinity, -.infinity, .nan] {
            XCTAssertThrowsError(try enc.encode(FloatModel(v: v)),
                "expected .throw to reject \(v)")
        }
    }

    func testFloatConvertToString() throws {
        let enc = YAMLEncoder(
            nonConformingFloatEncodingStrategy: .convertToString(
                positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan"
            )
        )
        // Each special value is emitted as the exact custom string, and
        // round-trips back through the decoder.
        let cases: [(Double, String)] = [
            (.infinity, "inf"),
            (-.infinity, "-inf"),
            (.nan, "nan"),
        ]
        for (value, text) in cases {
            let yaml = try enc.encode(FloatModel(v: value))
            XCTAssertEqual(yaml.trimmingCharacters(in: .whitespacesAndNewlines),
                           "v: \(text)", "yaml was:\n\(yaml)")
            let back = try YAMLDecoder().decode(FloatModel.self, from: yaml)
            if value.isNaN {
                XCTAssertTrue(back.v.isNaN, "expected NaN, got \(back.v)")
            } else {
                XCTAssertEqual(back.v, value, "round-trip mismatch for \(value)")
            }
        }
    }

    // MARK: Key strategies

    func testKeySnakeCase() throws {
        let m = KeyModel(firstName: "Corey", lastName: "Mahler")
        let enc = YAMLEncoder(keyEncodingStrategy: .convertToSnakeCase)
        let dec = YAMLDecoder(keyDecodingStrategy: .convertFromSnakeCase)
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("first_name"), "yaml was:\n\(yaml)")
        XCTAssertTrue(yaml.contains("last_name"), "yaml was:\n\(yaml)")
        let back = try dec.decode(KeyModel.self, from: yaml)
        XCTAssertEqual(back, m)
    }

    func testKeyCustom() throws {
        let m = KeyModel(firstName: "Corey", lastName: "Mahler")
        let enc = YAMLEncoder(keyEncodingStrategy: .custom { "k_\($0)" })
        let yaml = try enc.encode(m)
        XCTAssertTrue(yaml.contains("k_firstName"), "yaml was:\n\(yaml)")
        // The custom key is not reversible by the decoder, so decode the raw
        // mapping to confirm the key was written.
        let raw = try YAMLDecoder().decode([String: String].self, from: yaml)
        XCTAssertEqual(raw["k_firstName"], "Corey")
        XCTAssertEqual(raw["k_lastName"], "Mahler")
    }

    // MARK: Errors

    func testTypeMismatchError() throws {
        try assertDecodingError(
            .typeMismatch(expected: "mapping", found: "sequence"),
            at: []
        ) {
            _ = try YAMLDecoder().decode(NeedsKey.self, from: "- a\n- b\n")
        }
    }

    func testKeyNotFoundError() throws {
        try assertDecodingError(.keyNotFound("missing"), at: []) {
            _ = try YAMLDecoder().decode(NeedsKey.self, from: "other: 1\n")
        }
    }

    func testValueNotFoundError() throws {
        // A non-optional type decoding a null value is a missing value.
        // The top-level generic `decode<T>` throws `.valueNotFound` for a
        // null root before `init(from:)` runs.
        try assertDecodingError(
            .valueNotFound("a value of type NullWrapper"),
            at: []
        ) {
            _ = try YAMLDecoder().decode(NullWrapper.self, from: "null\n")
        }
    }

    func testDataCorruptedError() throws {
        try assertDecodingError(
            .dataCorrupted("cannot decode Int from string \"notanint\""),
            at: []
        ) {
            _ = try YAMLDecoder().decode(Int.self, from: "notanint\n")
        }
    }

    func testErrorNamesNestedLocation() throws {
        // A type error on a nested key must name that key, not root.
        // `name` is a sequence where a string is expected.
        let yaml = "name:\n  - a\n  - b\n"
        do {
            _ = try YAMLDecoder().decode(Inner.self, from: yaml)
            XCTFail("expected a decoding error")
        } catch let e as YAMLDecodingError {
            XCTAssertEqual(e.codingPath, ["name"])
            XCTAssertTrue(e.description.contains("at name"), "message was: \(e.description)")
        }
    }

    // MARK: Nested model in every emitter style

    private var optionSets: [EmitterOptions] {
        [
            EmitterOptions(),
            EmitterOptions(canonical: true),
            EmitterOptions(explicitDocumentStart: true, explicitDocumentEnd: true),
            EmitterOptions(indent: 4),
            EmitterOptions(indent: 1),
            EmitterOptions(lineWidth: 20),
            EmitterOptions(lineWidth: 40),
            EmitterOptions(explicitDocumentStart: true, explicitDocumentEnd: true, indent: 4, canonical: true),
            EmitterOptions(lineWidth: 20, canonical: true),
        ]
    }

    func testNestedModelRoundTripsInEveryStyle() throws {
        let scalars = ScalarModel(
            b: true, s: "hello", i: 42, d: 1.5, f: 1.5,
            i8: -5, i16: -300, i32: -70000, i64: -9000000000,
            u: 42, u8: 200, u16: 60000, u32: 4000000000, u64: 18000000000000
        )
        let nested = NestedModel(
            title: "hello", flag: true, ratio: 1.5, tags: ["a", "b"],
            inner: Inner(name: "corey", count: 3), map: ["x": 1, "y": 2]
        )
        let optionals = OptionalModel(present: "here", absent: nil)
        let enums = EnumModel(color: .green, shape: .rect(width: 3, height: 4))
        let dates = DateModel(when: Date(timeIntervalSince1970: 1_700_000_000))
        let data = DataModel(blob: Data([0x00, 0x01, 0x02, 0xFF]))
        let floats = FloatModel(v: 2.0)
        let keys = KeyModel(firstName: "Corey", lastName: "Mahler")
        let top = TopModel(
            scalars: scalars, nested: nested, optionals: optionals,
            enums: enums, dates: dates, data: data, floats: floats, keys: keys
        )
        let enc = YAMLEncoder(dateEncodingStrategy: .secondsSince1970)
        let dec = YAMLDecoder(dateDecodingStrategy: .secondsSince1970)
        for (i, options) in optionSets.enumerated() {
            var e = enc
            e.options = options
            let yaml = try e.encode(top)
            let back = try dec.decode(TopModel.self, from: yaml)
            XCTAssertEqual(back, top, "style \(i) round-trip mismatch; yaml was:\n\(yaml)")
        }
    }
}

// MARK: - Hex helpers for the custom Data strategy

private extension Data {
    func hexEncodedString() -> String {
        map { String(format: "%02x", $0) }.joined()
    }

    init?(hexString: String) {
        guard hexString.count % 2 == 0 else { return nil }
        var out = [UInt8]()
        var idx = hexString.startIndex
        while idx < hexString.endIndex {
            let next = hexString.index(idx, offsetBy: 2)
            guard let byte = UInt8(hexString[idx..<next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        self.init(out)
    }
}
