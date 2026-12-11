import Foundation

// MARK: - Errors

/// An error thrown while decoding a YAML document into a `Decodable` type.
///
/// Every error carries the `codingPath` — the keys and indices that locate
/// the problem in the document — so the message says where the problem is.
public struct YAMLDecodingError: Error, CustomStringConvertible {
    /// The kind of problem.
    public enum Reason: Equatable {
        /// A value of the wrong type was found where another type was expected.
        case typeMismatch(expected: String, found: String)
        /// A required value or key was absent.
        case valueNotFound(String)
        /// A key was not present in a mapping.
        case keyNotFound(String)
        /// A value could not be interpreted (e.g. a bad date or base64 string).
        case dataCorrupted(String)
    }

    public let reason: Reason
    /// The keys and indices that locate the problem, from the root outward.
    public let codingPath: [String]

    public init(reason: Reason, codingPath: [String]) {
        self.reason = reason
        self.codingPath = codingPath
    }

    /// A short description of the path, for error messages.
    public var location: String {
        codingPath.isEmpty ? "root" : codingPath.joined(separator: ".")
    }

    public var description: String {
        switch reason {
        case .typeMismatch(let expected, let found):
            return "type mismatch at \(location): expected \(expected), found \(found)"
        case .valueNotFound(let what):
            return "missing value at \(location): \(what)"
        case .keyNotFound(let key):
            return "missing key at \(location): \(key)"
        case .dataCorrupted(let detail):
            return "corrupted data at \(location): \(detail)"
        }
    }
}

// MARK: - Strategies

/// How to convert mapping keys before they are matched against a
/// `Decodable` type's keys. Mirrors Foundation's `JSONDecoder.KeyDecodingStrategy`.
public enum KeyDecodingStrategy: Sendable {
    /// Use the keys exactly as they appear in the document.
    case useDefaultKeys
    /// Convert `snake_case` keys to `camelCase` before matching.
    case convertFromSnakeCase
}

/// How to decode a `Date` from a YAML value. Mirrors Foundation's
/// `JSONDecoder.DateDecodingStrategy`, adapted to YAML: number-based
/// strategies read a number, string-based strategies read a string.
public enum DateDecodingStrategy {
    /// Decode from a number holding the seconds since 1970.
    case deferredToDate
    /// Decode from a number holding the seconds since 1970.
    case secondsSince1970
    /// Decode from a number holding the milliseconds since 1970.
    case millisecondsSince1970
    /// Decode from a string in ISO 8601 format.
    case iso8601
    /// Decode from a string using the given formatter.
    case formatted(DateFormatter)
    /// Decode from a string using the given closure.
    case custom((String) throws -> Date)
}

/// How to decode a `Data` from a YAML value. Mirrors Foundation's
/// `JSONDecoder.DataDecodingStrategy`.
public enum DataDecodingStrategy {
    /// Decode from a base64-encoded string.
    case base64
    /// Decode from a single unescaped character.
    case singleUnescapedCharacter
    /// Decode from a string using the given closure.
    case custom((String) throws -> Data)
}

// MARK: - Decoder

/// A `Decoder` that decodes a YAML document (composed into a `Value`) into a
/// `Decodable` type.
///
/// Use `YAMLDecoder().decode(_:from:)` to decode a YAML string. The decoder
/// supports structs, enums, optionals, arrays, dictionaries, `Date`, and
/// `Data`, with configurable key, date, and data strategies.
public struct YAMLDecoder {
    /// The key decoding strategy.
    public var keyDecodingStrategy: KeyDecodingStrategy
    /// The date decoding strategy.
    public var dateDecodingStrategy: DateDecodingStrategy
    /// The data decoding strategy.
    public var dataDecodingStrategy: DataDecodingStrategy

    /// Create a decoder with the given strategies.
    public init(
        keyDecodingStrategy: KeyDecodingStrategy = .useDefaultKeys,
        dateDecodingStrategy: DateDecodingStrategy = .deferredToDate,
        dataDecodingStrategy: DataDecodingStrategy = .base64
    ) {
        self.keyDecodingStrategy = keyDecodingStrategy
        self.dateDecodingStrategy = dateDecodingStrategy
        self.dataDecodingStrategy = dataDecodingStrategy
    }

    /// Decode a value of the given type from a YAML document.
    ///
    /// The document is composed under the Core schema; a stream with no
    /// documents, or whose first document is empty, decodes as `nil` for
    /// optional types and as an error for non-optional types.
    public func decode<T: Decodable>(_ type: T.Type, from yaml: String) throws -> T {
        let value = try YAML.load(yaml)
        let decoder = _YAMLDecoder(
            root: value,
            keyStrategy: keyDecodingStrategy,
            dateStrategy: dateDecodingStrategy,
            dataStrategy: dataDecodingStrategy
        )
        return try decoder.decode(type)
    }
}

// MARK: - Internal decoder

/// The internal `Decoder` implementation. Holds the root `Value` and the
/// strategies, and hands out containers that carry the current path.
struct _YAMLDecoder {
    let root: Value
    let keyStrategy: KeyDecodingStrategy
    let dateStrategy: DateDecodingStrategy
    let dataStrategy: DataDecodingStrategy

    /// The current coding path as strings (keys and indices).
    var path: [String] = []

    init(
        root: Value,
        keyStrategy: KeyDecodingStrategy,
        dateStrategy: DateDecodingStrategy,
        dataStrategy: DataDecodingStrategy
    ) {
        self.root = root
        self.keyStrategy = keyStrategy
        self.dateStrategy = dateStrategy
        self.dataStrategy = dataStrategy
    }

    /// Decode a top-level value of the given type.
    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        // Special-case the built-in types so the strategies apply.
        if type == Date.self {
            let date = try decodeDate(root, at: [])
            return date as! T
        }
        if type == Data.self {
            let data = try decodeData(root, at: [])
            return data as! T
        }
        if type == Bool.self {
            let b = try decodeBool(root, at: [])
            return b as! T
        }
        if type == String.self {
            let s = try decodeString(root, at: [])
            return s as! T
        }
        if type == Int.self {
            let i = try decodeInt(root, at: [])
            return i as! T
        }
        if type == Double.self {
            let d = try decodeDouble(root, at: [])
            return d as! T
        }
        if type == Float.self {
            let f = try decodeFloat(root, at: [])
            return f as! T
        }
        // For everything else, hand the value to the type's own decoding.
        let container = try singleValueContainer(for: root, at: [])
        return try container.decode(type)
    }

    // MARK: Scalar decoding (with strategies)

    func decodeBool(_ value: Value, at path: [String]) throws -> Bool {
        switch value {
        case .bool(let b): return b
        case .string(let s):
            if s == "true" || s == "True" || s == "TRUE" { return true }
            if s == "false" || s == "False" || s == "FALSE" { return false }
            throw YAMLDecodingError(
                reason: .dataCorrupted("cannot decode Bool from string \"\(s)\""),
                codingPath: path
            )
        default:
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "bool", found: value.kindName),
                codingPath: path
            )
        }
    }

    func decodeString(_ value: Value, at path: [String]) throws -> String {
        switch value {
        case .string(let s): return s
        case .int(let i): return String(i)
        case .float(let f): return String(f)
        case .bool(let b): return b ? "true" : "false"
        case .null: return ""
        default:
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "string", found: value.kindName),
                codingPath: path
            )
        }
    }

    func decodeInt(_ value: Value, at path: [String]) throws -> Int {
        switch value {
        case .int(let i): return Int(i)
        case .float(let f):
            guard f == f.rounded() else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Int from non-integer float \(f)"),
                    codingPath: path
                )
            }
            return Int(f)
        case .string(let s):
            guard let i = Int(s) else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Int from string \"\(s)\""),
                    codingPath: path
                )
            }
            return i
        default:
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "int", found: value.kindName),
                codingPath: path
            )
        }
    }

    func decodeDouble(_ value: Value, at path: [String]) throws -> Double {
        switch value {
        case .float(let f): return f
        case .int(let i): return Double(i)
        case .string(let s):
            guard let d = Double(s) else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Double from string \"\(s)\""),
                    codingPath: path
                )
            }
            return d
        default:
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "double", found: value.kindName),
                codingPath: path
            )
        }
    }

    func decodeFloat(_ value: Value, at path: [String]) throws -> Float {
        switch value {
        case .float(let f): return Float(f)
        case .int(let i): return Float(i)
        case .string(let s):
            guard let f = Float(s) else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Float from string \"\(s)\""),
                    codingPath: path
                )
            }
            return f
        default:
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "float", found: value.kindName),
                codingPath: path
            )
        }
    }

    func decodeDate(_ value: Value, at path: [String]) throws -> Date {
        switch dateStrategy {
        case .deferredToDate:
            let seconds = try decodeDouble(value, at: path)
            return Date(timeIntervalSinceReferenceDate: seconds)
        case .secondsSince1970:
            let seconds = try decodeDouble(value, at: path)
            return Date(timeIntervalSince1970: seconds)
        case .millisecondsSince1970:
            let ms = try decodeDouble(value, at: path)
            return Date(timeIntervalSince1970: ms / 1000.0)
        case .iso8601:
            let s = try decodeString(value, at: path)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: s) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: s) { return date }
            throw YAMLDecodingError(
                reason: .dataCorrupted("cannot decode Date from ISO 8601 string \"\(s)\""),
                codingPath: path
            )
        case .formatted(let formatter):
            let s = try decodeString(value, at: path)
            guard let date = formatter.date(from: s) else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Date from string \"\(s)\" with the given formatter"),
                    codingPath: path
                )
            }
            return date
        case .custom(let closure):
            let s = try decodeString(value, at: path)
            return try closure(s)
        }
    }

    func decodeData(_ value: Value, at path: [String]) throws -> Data {
        switch dataStrategy {
        case .base64:
            let s = try decodeString(value, at: path)
            guard let data = Data(base64Encoded: s) else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Data from base64 string \"\(s)\""),
                    codingPath: path
                )
            }
            return data
        case .singleUnescapedCharacter:
            let s = try decodeString(value, at: path)
            guard s.count == 1, let scalar = s.unicodeScalars.first else {
                throw YAMLDecodingError(
                    reason: .dataCorrupted("cannot decode Data from a single character: \"\(s)\""),
                    codingPath: path
                )
            }
            return Data([UInt8(scalar.value)])
        case .custom(let closure):
            let s = try decodeString(value, at: path)
            return try closure(s)
        }
    }

    // MARK: Containers

    func singleValueContainer(for value: Value, at path: [String]) throws -> _YAMLSingleValueContainer {
        _YAMLSingleValueContainer(decoder: self, value: value, path: path)
    }

    func keyedContainer<Key: CodingKey>(for value: Value, at path: [String]) throws -> _YAMLKeyedDecodingContainer<Key> {
        guard case .mapping(let entries) = value else {
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "mapping", found: value.kindName),
                codingPath: path
            )
        }
        return _YAMLKeyedDecodingContainer<Key>(decoder: self, entries: entries, path: path)
    }

    func unkeyedContainer(for value: Value, at path: [String]) throws -> _YAMLUnkeyedDecodingContainer {
        guard case .sequence(let elements) = value else {
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "sequence", found: value.kindName),
                codingPath: path
            )
        }
        return _YAMLUnkeyedDecodingContainer(decoder: self, elements: elements, path: path)
    }
}

// MARK: - CodingKey

/// A `CodingKey` backed by a string, used to report the decoder's path.
struct YAMLKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init(intValue: Int) { self.stringValue = String(intValue) }
}

// MARK: - Decoder conformance

extension _YAMLDecoder: Decoder {
    var codingPath: [CodingKey] {
        path.map { YAMLKey(stringValue: $0) }
    }

    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        try unkeyedContainer(for: root, at: path)
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard case .mapping(let entries) = root else {
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "mapping", found: root.kindName),
                codingPath: path
            )
        }
        let c = _YAMLKeyedDecodingContainer<Key>(decoder: self, entries: entries, path: path)
        return KeyedDecodingContainer<Key>(c)
    }

    func singleValueContainer() throws -> SingleValueDecodingContainer {
        try singleValueContainer(for: root, at: path)
    }
}

// MARK: - Value kind name

extension Value {
    /// A short name for this value's kind, used in error messages.
    var kindName: String {
        switch self {
        case .string: return "string"
        case .int: return "int"
        case .float: return "float"
        case .bool: return "bool"
        case .null: return "null"
        case .sequence: return "sequence"
        case .mapping: return "mapping"
        }
    }
}
