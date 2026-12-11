import Foundation

/// One entry in a composed mapping, keeping the key order of the document.
public struct MappingEntry: Equatable, Sendable {
    public let key: Value
    public let value: Value

    public init(key: Value, value: Value) {
        self.key = key
        self.value = value
    }
}

/// A composed YAML value, the result of composing a document's events
/// (M3) and resolving its scalars against a schema.
///
/// A mapping is an ordered array of entries so that a mapping's key order is
/// preserved. A duplicate key is a composition error (reported by the
/// composer, not representable here).
public enum Value: Equatable, Sendable {
    case string(String)
    case int(Int64)
    case float(Double)
    case bool(Bool)
    case null
    case sequence([Value])
    case mapping([MappingEntry])
}

extension Value {
    /// Whether this value is a mapping.
    public var isMapping: Bool {
        if case .mapping = self { return true }
        return false
    }

    /// Whether this value is a sequence.
    public var isSequence: Bool {
        if case .sequence = self { return true }
        return false
    }

    /// The mapping's entries, or `nil` if this is not a mapping.
    public var mappingEntries: [MappingEntry]? {
        if case .mapping(let entries) = self { return entries }
        return nil
    }

    /// The sequence's elements, or `nil` if this is not a sequence.
    public var sequenceElements: [Value]? {
        if case .sequence(let elements) = self { return elements }
        return nil
    }

    /// A short, human-readable description for diagnostics.
    public var description: String {
        switch self {
        case .string(let s): return "\"\(s)\""
        case .int(let i): return "\(i)"
        case .float(let f): return "\(f)"
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        case .sequence(let elements): return "[\(elements.map(\.description).joined(separator: ", "))]"
        case .mapping(let entries):
            return "{\(entries.map { "\($0.key.description): \($0.value.description)" }.joined(separator: ", "))}"
        }
    }
}

extension Value {
    /// Equality that treats two `NaN` floats as equal (IEEE `==` does not),
    /// so a document with `.nan` values compares as expected.
    public static func == (lhs: Value, rhs: Value) -> Bool {
        switch (lhs, rhs) {
        case (.string(let a), .string(let b)): return a == b
        case (.int(let a), .int(let b)): return a == b
        case (.float(let a), .float(let b)):
            if a.isNaN && b.isNaN { return true }
            return a == b
        case (.bool(let a), .bool(let b)): return a == b
        case (.null, .null): return true
        case (.sequence(let a), .sequence(let b)): return a == b
        case (.mapping(let a), .mapping(let b)): return a == b
        default: return false
        }
    }
}
