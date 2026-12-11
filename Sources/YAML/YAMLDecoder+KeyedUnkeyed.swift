import Foundation

// MARK: - Keyed container

/// A `KeyedDecodingContainerProtocol` backed by a YAML mapping.
struct _YAMLKeyedDecodingContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let decoder: _YAMLDecoder
    let entries: [MappingEntry]
    let path: [String]

    var codingPath: [CodingKey] {
        path.map { YAMLKey(stringValue: $0) }
    }

    var allKeys: [Key] {
        entries.compactMap { entry -> Key? in
            if case .string(let s) = entry.key {
                return Key(stringValue: decoder.keyStrategy.decode(s))
            }
            return nil
        }
    }

    /// Find the value for a key, applying the key strategy to the document key.
    private func value(forKey key: Key) -> Value? {
        let wanted = key.stringValue
        for entry in entries {
            if case .string(let s) = entry.key, decoder.keyStrategy.decode(s) == wanted {
                return entry.value
            }
        }
        return nil
    }

    private func requireValue(forKey key: Key) throws -> Value {
        guard let value = value(forKey: key) else {
            throw YAMLDecodingError(
                reason: .keyNotFound(key.stringValue),
                codingPath: path
            )
        }
        return value
    }

    /// Build a sub-decoder for a value at the given key.
    private func subDecoder(value: Value, key: Key) -> _YAMLDecoder {
        _YAMLDecoder(
            root: value,
            keyStrategy: decoder.keyStrategy,
            dateStrategy: decoder.dateStrategy,
            dataStrategy: decoder.dataStrategy
        )
        .withPath(path + [key.stringValue])
    }

    // MARK: Null

    func contains(_ key: Key) -> Bool {
        value(forKey: key) != nil
    }

    func decodeNil(forKey key: Key) throws -> Bool {
        guard let value = value(forKey: key) else { return true }
        if case .null = value { return true }
        return false
    }

    // MARK: Primitives

    func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool {
        try decoder.decodeBool(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    func decode(_ type: String.Type, forKey key: Key) throws -> String {
        try decoder.decodeString(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    func decode(_ type: Double.Type, forKey key: Key) throws -> Double {
        try decoder.decodeDouble(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    func decode(_ type: Float.Type, forKey key: Key) throws -> Float {
        try decoder.decodeFloat(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    func decode(_ type: Int.Type, forKey key: Key) throws -> Int {
        try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard let v = Int8(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in Int8"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard let v = Int16(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in Int16"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard let v = Int32(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in Int32"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 {
        Int64(try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue]))
    }

    func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard i >= 0, let u = UInt(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard i >= 0, let u = UInt8(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt8"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard i >= 0, let u = UInt16(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt16"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard i >= 0, let u = UInt32(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt32"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 {
        let i = try decoder.decodeInt(try requireValue(forKey: key), at: path + [key.stringValue])
        guard i >= 0, let u = UInt64(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt64"), codingPath: path)
        }
        return u
    }

    // MARK: Special types

    func decode(_ type: Date.Type, forKey key: Key) throws -> Date {
        try decoder.decodeDate(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    func decode(_ type: Data.Type, forKey key: Key) throws -> Data {
        try decoder.decodeData(try requireValue(forKey: key), at: path + [key.stringValue])
    }

    // MARK: Nested containers

    func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type,
        forKey key: Key
    ) throws -> KeyedDecodingContainer<NestedKey> {
        let value = try requireValue(forKey: key)
        guard case .mapping(let entries) = value else {
            throw YAMLDecodingError(
                reason: .typeMismatch(expected: "mapping", found: value.kindName),
                codingPath: path + [key.stringValue]
            )
        }
        let container = _YAMLKeyedDecodingContainer<NestedKey>(
            decoder: decoder,
            entries: entries,
            path: path + [key.stringValue]
        )
        return KeyedDecodingContainer<NestedKey>(container)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer {
        let value = try requireValue(forKey: key)
        return try decoder.unkeyedContainer(for: value, at: path + [key.stringValue])
    }

    func superDecoder() throws -> Decoder {
        _YAMLDecoder(
            root: .mapping(entries),
            keyStrategy: decoder.keyStrategy,
            dateStrategy: decoder.dateStrategy,
            dataStrategy: decoder.dataStrategy
        )
        .withPath(path)
    }

    func superDecoder(forKey key: Key) throws -> Decoder {
        let value = try requireValue(forKey: key)
        return subDecoder(value: value, key: key)
    }

    // MARK: Arbitrary types

    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        let value = try requireValue(forKey: key)
        return try subDecoder(value: value, key: key).decode(type)
    }

    func decodeIfPresent<T: Decodable>(
        _ type: T.Type,
        forKey key: Key
    ) throws -> T? {
        guard let value = value(forKey: key) else { return nil }
        if case .null = value { return nil }
        return try subDecoder(value: value, key: key).decode(type)
    }
}

// MARK: - Unkeyed container

/// An `UnkeyedDecodingContainer` backed by a YAML sequence.
final class _YAMLUnkeyedDecodingContainer: UnkeyedDecodingContainer {
    let decoder: _YAMLDecoder
    let elements: [Value]
    let path: [String]

    var codingPath: [CodingKey] {
        path.map { YAMLKey(stringValue: $0) }
    }

    var count: Int? { elements.count }
    var isAtEnd: Bool { currentIndex >= elements.count }
    var currentIndex: Int = 0

    init(decoder: _YAMLDecoder, elements: [Value], path: [String]) {
        self.decoder = decoder
        self.elements = elements
        self.path = path
    }

    private func nextValue() throws -> Value {
        guard !isAtEnd else {
            throw YAMLDecodingError(
                reason: .valueNotFound("an element at index \(currentIndex)"),
                codingPath: path
            )
        }
        let value = elements[currentIndex]
        currentIndex += 1
        return value
    }

    private func subDecoder(value: Value) -> _YAMLDecoder {
        _YAMLDecoder(
            root: value,
            keyStrategy: decoder.keyStrategy,
            dateStrategy: decoder.dateStrategy,
            dataStrategy: decoder.dataStrategy
        )
        .withPath(path + [String(currentIndex - 1)])
    }

    // MARK: Null

    func decodeNil() throws -> Bool {
        let value = try nextValue()
        if case .null = value { return true }
        return false
    }

    // MARK: Primitives

    func decode(_ type: Bool.Type) throws -> Bool {
        try decoder.decodeBool(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    func decode(_ type: String.Type) throws -> String {
        try decoder.decodeString(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    func decode(_ type: Double.Type) throws -> Double {
        try decoder.decodeDouble(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    func decode(_ type: Float.Type) throws -> Float {
        try decoder.decodeFloat(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    func decode(_ type: Int.Type) throws -> Int {
        try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    func decode(_ type: Int8.Type) throws -> Int8 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard let v = Int8(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in Int8"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int16.Type) throws -> Int16 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard let v = Int16(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in Int16"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int32.Type) throws -> Int32 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard let v = Int32(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in Int32"), codingPath: path)
        }
        return v
    }

    func decode(_ type: Int64.Type) throws -> Int64 {
        Int64(try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)]))
    }

    func decode(_ type: UInt.Type) throws -> UInt {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard i >= 0, let u = UInt(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt8.Type) throws -> UInt8 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard i >= 0, let u = UInt8(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt8"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt16.Type) throws -> UInt16 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard i >= 0, let u = UInt16(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt16"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt32.Type) throws -> UInt32 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard i >= 0, let u = UInt32(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt32"), codingPath: path)
        }
        return u
    }

    func decode(_ type: UInt64.Type) throws -> UInt64 {
        let i = try decoder.decodeInt(try nextValue(), at: path + [String(currentIndex - 1)])
        guard i >= 0, let u = UInt64(exactly: i) else {
            throw YAMLDecodingError(reason: .dataCorrupted("integer does not fit in UInt64"), codingPath: path)
        }
        return u
    }

    // MARK: Special types

    func decode(_ type: Date.Type) throws -> Date {
        try decoder.decodeDate(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    func decode(_ type: Data.Type) throws -> Data {
        try decoder.decodeData(try nextValue(), at: path + [String(currentIndex - 1)])
    }

    // MARK: Nested containers

    func nestedContainer<NestedKey: CodingKey>(
        keyedBy type: NestedKey.Type
    ) throws -> KeyedDecodingContainer<NestedKey> {
        let value = try nextValue()
        return KeyedDecodingContainer<NestedKey>(
            try decoder.keyedContainer(for: value, at: path + [String(currentIndex - 1)])
        )
    }

    func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer {
        let value = try nextValue()
        return try decoder.unkeyedContainer(for: value, at: path + [String(currentIndex - 1)])
    }

    func superDecoder() throws -> Decoder {
        try subDecoder(value: nextValue())
    }

    // MARK: Arbitrary types

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        let value = try nextValue()
        return try subDecoder(value: value).decode(type)
    }
}

// MARK: - Path helper

extension _YAMLDecoder {
    /// Return a copy of this decoder with the given coding path.
    func withPath(_ newPath: [String]) -> _YAMLDecoder {
        var copy = self
        copy.path = newPath
        return copy
    }
}
