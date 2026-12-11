// YAMLEncoder+Containers.swift
//
// The internal encoding containers for `YAMLEncoder`. Each container is a
// reference type so that the stdlib `KeyedEncodingContainer` /
// `UnkeyedEncodingContainer` wrappers (which are value types) hold a
// reference to the same instance, and mutations made through the wrapper are
// visible after `encode(to:)` returns. The encoder's `finish()` method calls
// `buildValue()` on the root container to produce the final `Value`.

import Foundation

// MARK: - Node

/// A node in the value tree being built by the encoder. Each container
/// writes its result into the node it was given.
final class _YAMLNode {
    let path: [String]
    var value: Value?
    var children: [_YAMLNode] = []
    /// The container that builds this node's value, if any. Leaf nodes
    /// (scalars) have no builder: their value is set directly.
    weak var builder: _YAMLBuildable?

    init(path: [String]) {
        self.path = path
    }

    /// Build this node's value, building any child nodes first.
    func build() {
        for child in children { child.build() }
        builder?.buildValue()
    }
}

// MARK: - Buildable

/// A container that can build its target node's value once encoding is done.
protocol _YAMLBuildable: AnyObject {
    func buildValue()
}

// MARK: - Keyed entries buffer

/// A shared buffer for keyed entries, so that a `superEncoder()` can append
/// to the same mapping as the current container.
final class _YAMLKeyedEntries {
    var entries: [(key: String, node: _YAMLNode)] = []
}

// MARK: - Keyed encoding container

final class _YAMLKeyedEncodingContainer<Key: CodingKey>: KeyedEncodingContainerProtocol, _YAMLBuildable {
    let encoder: _YAMLEncoder
    let target: _YAMLNode
    let path: [String]
    let entries: _YAMLKeyedEntries

    init(encoder: _YAMLEncoder, target: _YAMLNode, path: [String], entries: _YAMLKeyedEntries? = nil) {
        self.encoder = encoder
        self.target = target
        self.path = path
        self.entries = entries ?? _YAMLKeyedEntries()
        target.builder = self
    }

    var codingPath: [any CodingKey] { path.map { YAMLKey(stringValue: $0) } }

    private func applyKey(_ key: Key) -> String { encoder.applyKey(key.stringValue) }

    private func leaf(_ v: Value) -> _YAMLNode {
        let n = _YAMLNode(path: path)
        n.value = v
        return n
    }

    private func addEntry(_ key: Key, node: _YAMLNode) {
        entries.entries.append((key: applyKey(key), node: node))
    }

    // MARK: Required encode methods

    func encodeNil(forKey key: Key) throws {
        addEntry(key, node: leaf(.null))
    }

    func encode(_ value: Bool, forKey key: Key) throws {
        addEntry(key, node: leaf(.bool(value)))
    }

    func encode(_ value: String, forKey key: Key) throws {
        addEntry(key, node: leaf(.string(value)))
    }

    func encode(_ value: Double, forKey key: Key) throws {
        addEntry(key, node: leaf(try encoder.encodeFloat(value)))
    }

    func encode(_ value: Float, forKey key: Key) throws {
        addEntry(key, node: leaf(try encoder.encodeFloat(Double(value))))
    }

    func encode(_ value: Int, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: Int8, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: Int16, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: Int32, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: Int64, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(value)))
    }

    func encode(_ value: UInt, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt8, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt16, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt32, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt64, forKey key: Key) throws {
        addEntry(key, node: leaf(.int(Int64(value))))
    }

    func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        if let date = value as? Date {
            addEntry(key, node: leaf(try encoder.encodeDate(date)))
            return
        }
        if let data = value as? Data {
            addEntry(key, node: leaf(try encoder.encodeData(data)))
            return
        }
        let node = _YAMLNode(path: path + [applyKey(key)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        try value.encode(to: sub)
        try sub.finish()
        entries.entries.append((key: applyKey(key), node: node))
    }

    // MARK: encodeIfPresent

    func encodeIfPresent(_ value: Bool?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: String?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Double?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Float?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Int?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Int8?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Int16?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Int32?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: Int64?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: UInt?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: UInt8?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: UInt16?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: UInt32?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent(_ value: UInt64?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    func encodeIfPresent<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let v = value { try encode(v, forKey: key) }
    }

    // MARK: Nested containers

    func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
        let node = _YAMLNode(path: path + [applyKey(key)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLKeyedEncodingContainer<NestedKey>(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        entries.entries.append((key: applyKey(key), node: node))
        return KeyedEncodingContainer(c)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let node = _YAMLNode(path: path + [applyKey(key)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLUnkeyedEncodingContainer(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        entries.entries.append((key: applyKey(key), node: node))
        return c
    }

    // MARK: Super encoder

    func superEncoder() -> any Encoder {
        let node = _YAMLNode(path: path)
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLKeyedEncodingContainer<YAMLKey>(encoder: sub, target: node, path: path, entries: entries)
        sub.rootContainer = c
        return sub
    }

    func superEncoder(forKey key: Key) -> any Encoder {
        let node = _YAMLNode(path: path + [applyKey(key)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLKeyedEncodingContainer<YAMLKey>(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        entries.entries.append((key: applyKey(key), node: node))
        return sub
    }

    // MARK: Build

    func buildValue() {
        let mapped = entries.entries.map { (key: String, node: _YAMLNode) -> MappingEntry in
            node.build()
            return MappingEntry(key: .string(key), value: node.value ?? .null)
        }
        target.value = .mapping(mapped)
    }
}

// MARK: - Unkeyed encoding container

final class _YAMLUnkeyedEncodingContainer: UnkeyedEncodingContainer, _YAMLBuildable {
    let encoder: _YAMLEncoder
    let target: _YAMLNode
    let path: [String]
    var count: Int = 0
    var children: [_YAMLNode] = []

    var codingPath: [any CodingKey] { path.map { YAMLKey(stringValue: $0) } }

    init(encoder: _YAMLEncoder, target: _YAMLNode, path: [String]) {
        self.encoder = encoder
        self.target = target
        self.path = path
        target.builder = self
    }

    private func leaf(_ v: Value) -> _YAMLNode {
        let n = _YAMLNode(path: path + [String(count)])
        n.value = v
        return n
    }

    private func add(_ node: _YAMLNode) {
        children.append(node)
        count += 1
    }

    func encodeNil() throws {
        add(leaf(.null))
    }

    func encode(_ value: Bool) throws {
        add(leaf(.bool(value)))
    }

    func encode(_ value: String) throws {
        add(leaf(.string(value)))
    }

    func encode(_ value: Double) throws {
        add(leaf(try encoder.encodeFloat(value)))
    }

    func encode(_ value: Float) throws {
        add(leaf(try encoder.encodeFloat(Double(value))))
    }

    func encode(_ value: Int) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: Int8) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: Int16) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: Int32) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: Int64) throws {
        add(leaf(.int(value)))
    }

    func encode(_ value: UInt) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt8) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt16) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt32) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode(_ value: UInt64) throws {
        add(leaf(.int(Int64(value))))
    }

    func encode<T: Encodable>(_ value: T) throws {
        if let date = value as? Date {
            add(leaf(try encoder.encodeDate(date)))
            return
        }
        if let data = value as? Data {
            add(leaf(try encoder.encodeData(data)))
            return
        }
        let node = _YAMLNode(path: path + [String(count)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        try value.encode(to: sub)
        try sub.finish()
        add(node)
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        let node = _YAMLNode(path: path + [String(count)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLKeyedEncodingContainer<NestedKey>(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        add(node)
        return KeyedEncodingContainer(c)
    }

    func nestedUnkeyedContainer() -> UnkeyedEncodingContainer {
        let node = _YAMLNode(path: path + [String(count)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLUnkeyedEncodingContainer(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        add(node)
        return c
    }

    func superEncoder() -> any Encoder {
        let node = _YAMLNode(path: path + [String(count)])
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLSingleValueEncodingContainer(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        add(node)
        return sub
    }

    func buildValue() {
        let elems = children.map { child in
            child.build()
            return child.value ?? .null
        }
        target.value = .sequence(elems)
    }
}

// MARK: - Single-value encoding container

final class _YAMLSingleValueEncodingContainer: SingleValueEncodingContainer, _YAMLBuildable {
    let encoder: _YAMLEncoder
    let target: _YAMLNode
    let path: [String]
    /// Set when a nested container or superEncoder is created for this
    /// single value; built by `buildValue()`.
    var nestedNode: _YAMLNode?

    var codingPath: [any CodingKey] { path.map { YAMLKey(stringValue: $0) } }

    init(encoder: _YAMLEncoder, target: _YAMLNode, path: [String]) {
        self.encoder = encoder
        self.target = target
        self.path = path
    }

    func encodeNil() throws {
        target.value = .null
    }

    func encode(_ value: Bool) throws {
        target.value = .bool(value)
    }

    func encode(_ value: String) throws {
        target.value = .string(value)
    }

    func encode(_ value: Double) throws {
        target.value = try encoder.encodeFloat(value)
    }

    func encode(_ value: Float) throws {
        target.value = try encoder.encodeFloat(Double(value))
    }

    func encode(_ value: Int) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: Int8) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: Int16) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: Int32) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: Int64) throws {
        target.value = .int(value)
    }

    func encode(_ value: UInt) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: UInt8) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: UInt16) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: UInt32) throws {
        target.value = .int(Int64(value))
    }

    func encode(_ value: UInt64) throws {
        target.value = .int(Int64(value))
    }

    func encode<T: Encodable>(_ value: T) throws {
        if let date = value as? Date {
            target.value = try encoder.encodeDate(date)
            return
        }
        if let data = value as? Data {
            target.value = try encoder.encodeData(data)
            return
        }
        let node = _YAMLNode(path: path)
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        try value.encode(to: sub)
        try sub.finish()
        target.value = node.value
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
        let node = _YAMLNode(path: path)
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLKeyedEncodingContainer<NestedKey>(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        nestedNode = node
        target.value = nil
        return KeyedEncodingContainer(c)
    }

    func nestedUnkeyedContainer() -> UnkeyedEncodingContainer {
        let node = _YAMLNode(path: path)
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLUnkeyedEncodingContainer(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        nestedNode = node
        target.value = nil
        return c
    }

    func superEncoder() -> any Encoder {
        let node = _YAMLNode(path: path)
        let sub = _YAMLEncoder(
            target: node,
            keyStrategy: encoder.keyStrategy,
            dateStrategy: encoder.dateStrategy,
            dataStrategy: encoder.dataStrategy,
            floatStrategy: encoder.floatStrategy
        )
        let c = _YAMLSingleValueEncodingContainer(encoder: sub, target: node, path: node.path)
        sub.rootContainer = c
        nestedNode = node
        target.value = nil
        return sub
    }

    func buildValue() {
        // The single-value container sets target.value directly, unless a
        // nested container or superEncoder replaced it with a child node.
        if let node = nestedNode {
            node.build()
            target.value = node.value
        }
    }
}
