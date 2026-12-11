import Foundation

/// A byte span in the source text.
public struct Span: Equatable, Sendable {
    public let start: Int
    public let end: Int

    init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }
}

/// A node in the document tree, with a span over the source text.
public indirect enum DocumentNode: Equatable, Sendable {
    case scalar(value: Value, span: Span)
    case mapping(entries: [DocumentMappingEntry], span: Span)
    case sequence(elements: [DocumentNode], span: Span)

    public var value: Value? {
        switch self {
        case .scalar(let v, _): return v
        default: return nil
        }
    }

    public var span: Span {
        switch self {
        case .scalar(_, let s), .mapping(_, let s), .sequence(_, let s): return s
        }
    }

    public var isMapping: Bool {
        if case .mapping = self { return true }
        return false
    }

    public var isSequence: Bool {
        if case .sequence = self { return true }
        return false
    }

    public var mappingEntries: [DocumentMappingEntry] {
        if case .mapping(let entries, _) = self { return entries }
        return []
    }

    public var sequenceElements: [DocumentNode] {
        if case .sequence(let elements, _) = self { return elements }
        return []
    }
}

/// A key-value pair in a mapping node.
public struct DocumentMappingEntry: Equatable, Sendable {
    public let key: DocumentNode
    public let value: DocumentNode

    init(key: DocumentNode, value: DocumentNode) {
        self.key = key
        self.value = value
    }
}

/// A YAML document with span-annotated nodes over the source text.
///
/// Supports replacing, adding, and removing values by path while
/// preserving all other bytes (comments, blank lines, scalar styles,
/// key order) verbatim.
public struct Document {
    public let source: String
    public let root: DocumentNode?

    /// Edits to apply: (span, replacement text).
    private var edits: [(span: Span, replacement: String)] = []

    /// Parse a YAML document, building a span-annotated tree.
    public init(source: String) throws {
        self.source = source
        let bytes = Array(source.utf8)
        let scanner = try Scanner(bytes)
        let tokens = try scanner.all()
        let marks = scanner.consumedMarks

        guard tokens.count == marks.count else {
            throw DocumentError.markMismatch
        }

        let builder = DocumentBuilder(tokens: tokens, marks: marks)
        self.root = try builder.build()
    }

    /// Replace the value at the given path.
    public mutating func replace(at path: [String], with value: Value) throws {
        guard let target = node(at: path) else {
            throw DocumentError.pathNotFound(path)
        }
        // When the replacement is a collection, indent its lines to match
        // the value's position (two columns in from the key's line).
        let indent: String
        switch value {
        case .mapping, .sequence:
            if path.count >= 2,
               let parent = node(at: Array(path.dropLast())),
               parent.isMapping,
               let entry = parent.mappingEntries.first(where: {
                   if case .scalar(let v, _) = $0.key, case .string(let s) = v,
                      s == path[path.count - 1] { return true }
                   return false
               }) {
                indent = indentation(ofLineContaining: entry.key.span.start) + "  "
            } else {
                indent = "  "
            }
        default:
            indent = ""
        }
        let text = try Self.render(value: value, indent: indent)
        // When the replacement is multi-line (a collection), the value's
        // own line must become just the key, with the collection on the
        // following lines. Extend the span start back over the space after
        // the colon and prepend a newline so the first collection line
        // starts on its own line at the right indent.
        var span = target.span
        if text.contains("\n") {
            let bytes = Array(source.utf8)
            var start = span.start
            while start > 0, bytes[start - 1] == 0x20 {
                start -= 1
            }
            span = Span(start: start, end: span.end)
            edits.append((span: span, replacement: "\n" + text))
        } else {
            edits.append((span: span, replacement: text))
        }
    }

    /// Remove the value at the given path.
    ///
    /// For a mapping entry, the whole line is removed (from the start of the
    /// line, including its leading indentation, through the trailing
    /// newline), so no dangling `key:` or stray indentation is left.
    public mutating func remove(at path: [String]) throws {
        let (_, entry) = try entry(at: path)
        let start = lineStart(of: entry.key.span.start)
        var end = entry.value.span.end
        // Extend past the trailing newline so the whole line goes away.
        let bytes = Array(source.utf8)
        if end < bytes.count, bytes[end] == 0x0A {
            end += 1
        }
        edits.append((span: Span(start: start, end: end), replacement: ""))
    }

    /// Add a new key-value pair to the mapping at the given path.
    ///
    /// The new entry is inserted after the mapping's last entry, indented
    /// to match the existing entries.
    public mutating func add(at path: [String], key: String, value: Value) throws {
        guard let parent = node(at: path), parent.isMapping else {
            throw DocumentError.notAMapping(path)
        }
        let entries = parent.mappingEntries
        let indent: String
        if let lastEntry = entries.last {
            indent = indentation(ofLineContaining: lastEntry.key.span.start)
        } else {
            indent = indentation(ofLineContaining: parent.span.start)
        }
        let text = try Self.renderEntry(key: key, value: value, indent: indent)
        guard let lastEntry = entries.last else {
            let span = Span(start: parent.span.start, end: parent.span.start)
            edits.append((span: span, replacement: text))
            return
        }
        let lastValueSpan = lastEntry.value.span
        let insertPoint = Span(start: lastValueSpan.end, end: lastValueSpan.end)
        edits.append((span: insertPoint, replacement: "\n" + indent + text))
    }

    /// The source text with all edits applied.
    ///
    /// Splices on bytes so multibyte (non-ASCII) input is handled
    /// correctly; spans are byte offsets into the source. Edits are
    /// applied from the highest offset down so that each edit's span is
    /// still valid when it is applied (a lower edit never shifts a
    /// higher one).
    public var output: String {
        var bytes = Array(source.utf8)
        let ordered = edits.sorted { $0.span.start > $1.span.start }
        for edit in ordered {
            let replacement = Array(edit.replacement.utf8)
            bytes.replaceSubrange(edit.span.start..<edit.span.end, with: replacement)
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// The byte offset of the start of the line containing the given offset.
    private func lineStart(of offset: Int) -> Int {
        let bytes = Array(source.utf8)
        var lineStart = offset
        while lineStart > 0, bytes[lineStart - 1] != 0x0A {
            lineStart -= 1
        }
        return lineStart
    }

    /// The leading whitespace of the line that contains the given byte offset.
    private func indentation(ofLineContaining offset: Int) -> String {
        let bytes = Array(source.utf8)
        let lineStart = lineStart(of: offset)
        var i = lineStart
        while i < bytes.count, bytes[i] == 0x20 || bytes[i] == 0x09 {
            i += 1
        }
        return String(decoding: bytes[lineStart..<i], as: UTF8.self)
    }

    /// Find the node at the given path.
    private func node(at path: [String]) -> DocumentNode? {
        guard let root else { return nil }
        var current = root
        for key in path {
            if current.isMapping {
                guard let entry = current.mappingEntries.first(where: {
                    if case .scalar(let v, _) = $0.key, case .string(let s) = v, s == key {
                        return true
                    }
                    return false
                }) else { return nil }
                current = entry.value
            } else if current.isSequence {
                guard let idx = Int(key), idx < current.sequenceElements.count else {
                    return nil
                }
                current = current.sequenceElements[idx]
            } else {
                return nil
            }
        }
        return current
    }

    /// Find the mapping that owns the value at `path` and the entry for it.
    ///
    /// The last element of `path` is the key of the entry; the rest of the
    /// path locates the parent mapping.
    private func entry(at path: [String]) throws -> (parent: DocumentNode, entry: DocumentMappingEntry) {
        guard !path.isEmpty else {
            throw DocumentError.pathNotFound(path)
        }
        let key = path[path.count - 1]
        let parentPath = Array(path.dropLast())
        guard let parent = node(at: parentPath), parent.isMapping else {
            throw DocumentError.notAMapping(path)
        }
        guard let entry = parent.mappingEntries.first(where: {
            if case .scalar(let v, _) = $0.key, case .string(let s) = v, s == key {
                return true
            }
            return false
        }) else {
            throw DocumentError.pathNotFound(path)
        }
        return (parent, entry)
    }
}

/// Errors from the Document layer.
public enum DocumentError: Error, Equatable {
    case markMismatch
    case pathNotFound([String])
    case notAMapping([String])
}
