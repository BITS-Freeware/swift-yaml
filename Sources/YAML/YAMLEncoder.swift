import Foundation

// MARK: - Strategies

/// How to convert a `Codable` type's keys before they are written to the
/// document. Mirrors Foundation's `JSONEncoder.KeyEncodingStrategy`.
public enum KeyEncodingStrategy: Sendable {
    /// Use the keys exactly as the type declares them.
    case useDefaultKeys
    /// Convert `camelCase` keys to `snake_case` before writing.
    case convertToSnakeCase
    /// Convert keys using the given closure.
    case custom(@Sendable (String) -> String)
}

/// How to encode a `Date` into a YAML value. Mirrors Foundation's
/// `JSONEncoder.DateEncodingStrategy`, adapted to YAML: number-based
/// strategies write a number, string-based strategies write a string.
public enum DateEncodingStrategy {
    /// Encode as the seconds since the reference date.
    case deferredToDate
    /// Encode as the seconds since 1970.
    case secondsSince1970
    /// Encode as the milliseconds since 1970.
    case millisecondsSince1970
    /// Encode as an ISO 8601 string.
    case iso8601
    /// Encode as a string using the given formatter.
    case formatted(DateFormatter)
    /// Encode using the given closure.
    case custom(@Sendable (Date) throws -> String)
}

/// How to encode a `Data` into a YAML value. Mirrors Foundation's
/// `JSONEncoder.DataEncodingStrategy`.
public enum DataEncodingStrategy {
    /// Encode as a base64-encoded string.
    case base64
    /// Encode using the given closure.
    case custom(@Sendable (Data) throws -> String)
}

/// How to encode a non-conforming float (NaN or infinity). Mirrors
/// Foundation's `JSONEncoder.NonConformingFloatEncodingStrategy`.
public enum NonConformingFloatEncodingStrategy: Sendable {
    /// Throw an error when a non-conforming float is encoded.
    case `throw`
    /// Encode as a string using the given representations.
    case convertToString(positiveInfinity: String, negativeInfinity: String, nan: String)
}

// MARK: - Encoder

/// An `Encoder` that encodes a `Codable` type into a YAML document.
///
/// Use `YAMLEncoder().encode(_:)` to encode a value to a YAML string. The
/// encoder supports structs, enums, optionals, arrays, dictionaries, `Date`,
/// and `Data`, with configurable key, date, data, and float strategies.
public struct YAMLEncoder {
    /// The key encoding strategy.
    public var keyEncodingStrategy: KeyEncodingStrategy
    /// The date encoding strategy.
    public var dateEncodingStrategy: DateEncodingStrategy
    /// The data encoding strategy.
    public var dataEncodingStrategy: DataEncodingStrategy
    /// The non-conforming float encoding strategy.
    public var nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy
    /// The emitter options used to render the document.
    public var options: EmitterOptions

    /// Create an encoder with the given strategies and options.
    public init(
        keyEncodingStrategy: KeyEncodingStrategy = .useDefaultKeys,
        dateEncodingStrategy: DateEncodingStrategy = .iso8601,
        dataEncodingStrategy: DataEncodingStrategy = .base64,
        nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy = .throw,
        options: EmitterOptions = EmitterOptions()
    ) {
        self.keyEncodingStrategy = keyEncodingStrategy
        self.dateEncodingStrategy = dateEncodingStrategy
        self.dataEncodingStrategy = dataEncodingStrategy
        self.nonConformingFloatEncodingStrategy = nonConformingFloatEncodingStrategy
        self.options = options
    }

    /// Encode a value of the given type into a YAML document.
    public func encode<T: Encodable>(_ value: T) throws -> String {
        let root = _YAMLNode(path: [])
        let encoder = _YAMLEncoder(
            target: root,
            keyStrategy: keyEncodingStrategy,
            dateStrategy: dateEncodingStrategy,
            dataStrategy: dataEncodingStrategy,
            floatStrategy: nonConformingFloatEncodingStrategy
        )
        if let date = value as? Date {
            root.value = try encoder.encodeDate(date)
        } else if let data = value as? Data {
            root.value = try encoder.encodeData(data)
        } else {
            try value.encode(to: encoder)
        }
        let rootValue = try encoder.finish()
        var events: [Event] = [.streamStart, .documentStart(explicit: options.explicitDocumentStart)]
        events.append(contentsOf: Self.valueToEvents(rootValue))
        events.append(contentsOf: [.documentEnd(explicit: options.explicitDocumentEnd), .streamEnd])
        return try Emitter(options: options).emit(events)
    }
}

// MARK: - Internal encoder

/// The internal `Encoder` implementation. Holds a target node whose `value`
/// this encoder fills, plus the strategies. The container it creates is kept
/// as a reference so `finish()` can build the target's value after the type
/// has finished encoding.
final class _YAMLEncoder: Encoder {
    let target: _YAMLNode
    let keyStrategy: KeyEncodingStrategy
    let dateStrategy: DateEncodingStrategy
    let dataStrategy: DataEncodingStrategy
    let floatStrategy: NonConformingFloatEncodingStrategy
    let path: [String]
    var rootContainer: _YAMLBuildable?

    init(
        target: _YAMLNode,
        keyStrategy: KeyEncodingStrategy,
        dateStrategy: DateEncodingStrategy,
        dataStrategy: DataEncodingStrategy,
        floatStrategy: NonConformingFloatEncodingStrategy
    ) {
        self.target = target
        self.keyStrategy = keyStrategy
        self.dateStrategy = dateStrategy
        self.dataStrategy = dataStrategy
        self.floatStrategy = floatStrategy
        self.path = target.path
    }

    var codingPath: [any CodingKey] { path.map { YAMLKey(stringValue: $0) } }
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        let c = _YAMLKeyedEncodingContainer<Key>(encoder: self, target: target, path: path)
        rootContainer = c
        return KeyedEncodingContainer(c)
    }

    func unkeyedContainer() -> UnkeyedEncodingContainer {
        let c = _YAMLUnkeyedEncodingContainer(encoder: self, target: target, path: path)
        rootContainer = c
        return c
    }

    func singleValueContainer() -> SingleValueEncodingContainer {
        let c = _YAMLSingleValueEncodingContainer(encoder: self, target: target, path: path)
        rootContainer = c
        return c
    }

    /// Build the target's value from the container that was created and
    /// return it. Called once, after `encode(to:)` has returned.
    func finish() throws -> Value {
        rootContainer?.buildValue()
        guard let value = target.value else {
            throw EncodingError.invalidValue(
                target,
                EncodingError.Context(
                    codingPath: path.map { YAMLKey(stringValue: $0) },
                    debugDescription: "the encoded value produced no YAML value"
                )
            )
        }
        return value
    }

    // MARK: Scalar helpers

    func encodeDate(_ date: Date) throws -> Value {
        switch dateStrategy {
        case .deferredToDate:
            return .float(date.timeIntervalSinceReferenceDate)
        case .secondsSince1970:
            return .float(date.timeIntervalSince1970)
        case .millisecondsSince1970:
            return .float(date.timeIntervalSince1970 * 1000.0)
        case .iso8601:
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return .string(formatter.string(from: date))
        case .formatted(let formatter):
            return .string(formatter.string(from: date))
        case .custom(let closure):
            return .string(try closure(date))
        }
    }

    func encodeData(_ data: Data) throws -> Value {
        switch dataStrategy {
        case .base64:
            return .string(data.base64EncodedString())
        case .custom(let closure):
            return .string(try closure(data))
        }
    }

    func encodeFloat(_ value: Double) throws -> Value {
        if value.isNaN || value.isInfinite {
            switch floatStrategy {
            case .throw:
                throw EncodingError.invalidValue(value, EncodingError.Context(
                    codingPath: path.map { YAMLKey(stringValue: $0) },
                    debugDescription: "cannot encode \(value) as a YAML float"
                ))
            case .convertToString(let pos, let neg, let nan):
                let s: String
                if value.isNaN { s = nan }
                else if value > 0 { s = pos }
                else { s = neg }
                return .string(s)
            }
        }
        return .float(value)
    }

    /// Apply the key encoding strategy to a key string.
    func applyKey(_ key: String) -> String {
        switch keyStrategy {
        case .useDefaultKeys:
            return key
        case .convertToSnakeCase:
            return key.camelCaseToSnakeCase
        case .custom(let closure):
            return closure(key)
        }
    }
}

// MARK: - Value to events

extension YAMLEncoder {
    /// Convert a `Value` into the `Event`s that render it.
    static func valueToEvents(_ value: Value) -> [Event] {
        switch value {
        case .null:
            return [.scalar(style: .plain, value: "null", anchor: nil, tag: nil)]
        case .bool(let b):
            return [.scalar(style: .plain, value: b ? "true" : "false", anchor: nil, tag: nil)]
        case .int(let i):
            return [.scalar(style: .plain, value: String(i), anchor: nil, tag: nil)]
        case .float(let f):
            return [.scalar(style: .plain, value: Self.floatString(f), anchor: nil, tag: nil)]
        case .string(let s):
            return [.scalar(style: Self.style(for: s), value: s, anchor: nil, tag: nil)]
        case .sequence(let elements):
            var events: [Event] = [.sequenceStart(flow: false, anchor: nil, tag: nil)]
            for element in elements {
                events.append(contentsOf: valueToEvents(element))
            }
            events.append(.sequenceEnd)
            return events
        case .mapping(let entries):
            var events: [Event] = [.mappingStart(flow: false, anchor: nil, tag: nil)]
            for entry in entries {
                events.append(contentsOf: valueToEvents(entry.key))
                events.append(contentsOf: valueToEvents(entry.value))
            }
            events.append(.mappingEnd)
            return events
        }
    }

    /// A plain-safe rendering of a `Double` that round-trips under the Core
    /// schema. Swift's `String(Double)` always includes a decimal point, so a
    /// whole number like `2.0` renders as `2.0` and re-parses as a float.
    static func floatString(_ f: Double) -> String {
        if f.isNaN { return ".nan" }
        if f == .infinity { return ".inf" }
        if f == -.infinity { return "-.inf" }
        return String(f)
    }

    /// Choose a scalar style for a string so it re-parses to the same string.
    static func style(for value: String) -> ScalarStyle {
        if value.contains("\n") { return .literal }
        if plainSafe(value) && resolvesToString(value) { return .plain }
        return .doubleQuoted
    }

    /// Whether a value is safe to emit as a plain scalar, mirroring the
    /// emitter's structural checks.
    static func plainSafe(_ value: String) -> Bool {
        if value.isEmpty { return true }
        if value.hasPrefix(" ") { return false }
        if value.hasSuffix(" ") { return false }
        if value.hasSuffix(":") { return false }
        if value.contains(": ") || value.contains(" #") { return false }
        if value.contains("\n") { return false }
        let first = value.first!
        let conditional: Set<Character> = ["-", "?", ":"]
        let always: Set<Character> = [",", "[", "]", "{", "}", "#", "&", "*", "!", "|", ">", "'", "\"", "%", "@", "`"]
        if always.contains(first) { return false }
        if conditional.contains(first) {
            if value.count == 1 { return false }
            if value[value.index(after: value.startIndex)] == " " { return false }
        }
        return true
    }

    /// Whether a plain scalar re-resolves to a string under the Core schema.
    static func resolvesToString(_ value: String) -> Bool {
        let v = Composer.resolveScalar(value, style: .plain, tag: nil, schema: .core)
        if case .string = v { return true }
        return false
    }
}

extension String {
    /// Convert a `camelCase` string to `snake_case`.
    var camelCaseToSnakeCase: String {
        var out = ""
        var previousWasLower = false
        for ch in self {
            if ch.isUppercase {
                if previousWasLower { out += "_" }
                out += ch.lowercased()
                previousWasLower = false
            } else {
                out.append(ch)
                previousWasLower = ch.isLowercase
            }
        }
        return out
    }
}
