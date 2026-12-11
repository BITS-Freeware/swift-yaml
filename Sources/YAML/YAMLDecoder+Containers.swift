import Foundation

// MARK: - Key strategy

extension KeyDecodingStrategy {
    /// Convert a key from the document into the key the type expects.
    func decode(_ key: String) -> String {
        switch self {
        case .useDefaultKeys:
            return key
        case .convertFromSnakeCase:
            return key.snakeCaseToCamelCase
        }
    }
}

extension String {
    /// Convert a `snake_case` string to `camelCase`.
    var snakeCaseToCamelCase: String {
        let parts = split(separator: "_", omittingEmptySubsequences: true)
        guard let first = parts.first else { return self }
        let head = first.lowercased()
        let tail = parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
        return ([head] + tail).joined()
    }
}

// MARK: - Single value container

/// A `SingleValueDecodingContainer` backed by a single `Value`.
struct _YAMLSingleValueContainer: SingleValueDecodingContainer {
    let decoder: _YAMLDecoder
    let value: Value
    let path: [String]

    var debugDescription: String {
        "YAMLSingleValueContainer(\(value.kindName) at \(path.joined(separator: ".")))"
    }

    var codingPath: [CodingKey] {
        path.map { YAMLKey(stringValue: $0) }
    }

    // MARK: Null

    func decodeNil() -> Bool {
        if case .null = value { return true }
        return false
    }

    // MARK: Primitives

    func decode(_ type: Bool.Type) throws -> Bool {
        try decoder.decodeBool(value, at: path)
    }

    func decode(_ type: String.Type) throws -> String {
        try decoder.decodeString(value, at: path)
    }

    func decode(_ type: Double.Type) throws -> Double {
        try decoder.decodeDouble(value, at: path)
    }

    func decode(_ type: Float.Type) throws -> Float {
        try decoder.decodeFloat(value, at: path)
    }

    func decode(_ type: Int.Type) throws -> Int {
        try decoder.decodeInt(value, at: path)
    }

    func decode(_ type: Int8.Type) throws -> Int8 {
        let i = try decoder.decodeInt(value, at: path)
        guard let v = Int8(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer value does not fit in Int8"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int16.Type) throws -> Int16 {
        let i = try decoder.decodeInt(value, at: path)
        guard let v = Int16(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer value does not fit in Int16"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int32.Type) throws -> Int32 {
        let i = try decoder.decodeInt(value, at: path)
        guard let v = Int32(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer value does not fit in Int32"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int64.Type) throws -> Int64 {
        Int64(try decoder.decodeInt(value, at: path))
    }

    func decode(_ type: UInt.Type) throws -> UInt {
        let i = try decoder.decodeInt(value, at: path)
        guard i >= 0, let u = UInt(exactly: i) else {
            throw YAMLDecodingError(
                reason: .dataCorrupted("integer value does not fit in UInt"),
                codingPath: path
            )
        }
        return u
    }

    func decode(_ type: UInt8.Type) throws -> UInt8 {
        let i = try decoder.decodeInt(value, at: path)
        guard i >= 0, let u = UInt8(exactly: i) else {
            throw YAMLDecodingError(
                reason: .dataCorrupted("integer value does not fit in UInt8"),
                codingPath: path
            )
        }
        return u
    }

    func decode(_ type: UInt16.Type) throws -> UInt16 {
        let i = try decoder.decodeInt(value, at: path)
        guard i >= 0, let u = UInt16(exactly: i) else {
            throw YAMLDecodingError(
                reason: .dataCorrupted("integer value does not fit in UInt16"),
                codingPath: path
            )
        }
        return u
    }

    func decode(_ type: UInt32.Type) throws -> UInt32 {
        let i = try decoder.decodeInt(value, at: path)
        guard i >= 0, let u = UInt32(exactly: i) else {
            throw YAMLDecodingError(
                reason: .dataCorrupted("integer value does not fit in UInt32"),
                codingPath: path
            )
        }
        return u
    }

    func decode(_ type: UInt64.Type) throws -> UInt64 {
        let i = try decoder.decodeInt(value, at: path)
        guard i >= 0, let u = UInt64(exactly: i) else {
            throw YAMLDecodingError(
                reason: .dataCorrupted("integer value does not fit in UInt64"),
                codingPath: path
            )
        }
        return u
    }

    // MARK: Special types

    func decode(_ type: Date.Type) throws -> Date {
        try decoder.decodeDate(value, at: path)
    }

    func decode(_ type: Data.Type) throws -> Data {
        try decoder.decodeData(value, at: path)
    }

    // MARK: Arbitrary types

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        // A null value decodes as nil for optionals; for a non-optional type
        // this is a missing value.
        if decodeNil() {
            throw YAMLDecodingError(
                reason: .valueNotFound("a value of type \(type)"),
                codingPath: path
            )
        }
        // Hand the value to the type's own `init(from:)` through a sub-decoder
        // rooted at this value. The type picks the right container (keyed for
        // structs, unkeyed for arrays, single for scalars).
        let sub = _YAMLDecoder(
            root: value,
            keyStrategy: decoder.keyStrategy,
            dateStrategy: decoder.dateStrategy,
            dataStrategy: decoder.dataStrategy
        ).withPath(path)
        return try T(from: sub)
    }
}
