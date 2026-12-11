import Foundation

/// Builds a span-annotated tree from a token stream and marks.
final class DocumentBuilder {
    let tokens: [Token]
    let marks: [TokenMark]
    private var index = 0

    init(tokens: [Token], marks: [TokenMark]) {
        self.tokens = tokens
        self.marks = marks
    }

    /// Build the root node (or nil for an empty document).
    func build() throws -> DocumentNode? {
        guard index < tokens.count, tokens[index] == .streamStart else {
            return nil
        }
        index += 1

        if index < tokens.count, tokens[index] == .streamEnd {
            return nil
        }

        return try buildNode()
    }

    /// Build a node starting at the current token index.
    private func buildNode() throws -> DocumentNode {
        guard index < tokens.count else {
            throw DocumentError.markMismatch
        }

        let token = tokens[index]
        switch token {
        case .scalar(let value, let style):
            let span = Span(start: marks[index].start, end: marks[index].end)
            index += 1
            return .scalar(value: Self.resolve(value: value, style: style), span: span)

        case .blockMappingStart:
            return try buildBlockMapping()

        case .flowMappingStart:
            return try buildFlowMapping()

        case .blockSequenceStart:
            return try buildBlockSequence()

        case .flowSequenceStart:
            return try buildFlowSequence()

        case .alias:
            index += 1
            return .scalar(value: .null, span: Span(start: marks[index - 1].start, end: marks[index - 1].end))

        case .anchor:
            index += 1
            return try buildNode()

        case .tag:
            index += 1
            return try buildNode()

        default:
            index += 1
            return .scalar(value: .null, span: Span(start: marks[index - 1].start, end: marks[index - 1].end))
        }
    }

    /// Build a block mapping.
    private func buildBlockMapping() throws -> DocumentNode {
        let startIdx = index
        index += 1

        var entries: [DocumentMappingEntry] = []
        var firstContent: Int? = nil
        var lastContent: Int? = nil

        while index < tokens.count, tokens[index] != .blockEnd {
            guard tokens[index] == .key else { break }
            index += 1

            let keyNode = try buildNode()
            if firstContent == nil { firstContent = marks[index - 1].start }

            if index < tokens.count, tokens[index] == .value {
                index += 1
                let valueNode = try buildNode()
                lastContent = marks[index - 1].end
                entries.append(DocumentMappingEntry(key: keyNode, value: valueNode))
            } else {
                let nullSpan = Span(start: keyNode.span.end, end: keyNode.span.end)
                entries.append(DocumentMappingEntry(key: keyNode, value: .scalar(value: .null, span: nullSpan)))
                lastContent = keyNode.span.end
            }
        }

        if index < tokens.count, tokens[index] == .blockEnd {
            index += 1
        }

        let span = computeSpan(firstContent: firstContent, lastContent: lastContent, startIdx: startIdx)
        return .mapping(entries: entries, span: span)
    }

    /// Build a flow mapping.
    private func buildFlowMapping() throws -> DocumentNode {
        let startIdx = index
        index += 1

        var entries: [DocumentMappingEntry] = []

        while index < tokens.count, tokens[index] != .flowMappingEnd {
            if tokens[index] == .flowEntry {
                index += 1
                continue
            }

            let keyNode = try buildNode()

            var valueNode: DocumentNode
            if index < tokens.count, tokens[index] == .value {
                index += 1
                valueNode = try buildNode()
            } else {
                valueNode = .scalar(value: .null, span: Span(start: keyNode.span.end, end: keyNode.span.end))
            }
            entries.append(DocumentMappingEntry(key: keyNode, value: valueNode))
        }

        if index < tokens.count, tokens[index] == .flowMappingEnd {
            index += 1
        }

        let startMark = marks[startIdx]
        let endMark = marks[index - 1]
        let span = Span(start: startMark.start, end: endMark.end)
        return .mapping(entries: entries, span: span)
    }

    /// Build a block sequence.
    private func buildBlockSequence() throws -> DocumentNode {
        let startIdx = index
        index += 1

        var elements: [DocumentNode] = []
        var firstContent: Int? = nil
        var lastContent: Int? = nil

        while index < tokens.count, tokens[index] != .blockEnd {
            guard tokens[index] == .blockEntry else { break }
            index += 1

            let element = try buildNode()
            if firstContent == nil { firstContent = marks[index - 1].start }
            lastContent = marks[index - 1].end
            elements.append(element)
        }

        if index < tokens.count, tokens[index] == .blockEnd {
            index += 1
        }

        let span = computeSpan(firstContent: firstContent, lastContent: lastContent, startIdx: startIdx)
        return .sequence(elements: elements, span: span)
    }

    /// Build a flow sequence.
    private func buildFlowSequence() throws -> DocumentNode {
        let startIdx = index
        index += 1

        var elements: [DocumentNode] = []

        while index < tokens.count, tokens[index] != .flowSequenceEnd {
            if tokens[index] == .flowEntry {
                index += 1
                continue
            }

            let element = try buildNode()
            elements.append(element)
        }

        if index < tokens.count, tokens[index] == .flowSequenceEnd {
            index += 1
        }

        let startMark = marks[startIdx]
        let endMark = marks[index - 1]
        let span = Span(start: startMark.start, end: endMark.end)
        return .sequence(elements: elements, span: span)
    }

    /// Compute a span from the first and last content token.
    private func computeSpan(firstContent: Int?, lastContent: Int?, startIdx: Int) -> Span {
        if let first = firstContent, let last = lastContent {
            return Span(start: first, end: last)
        }
        let mark = marks[startIdx]
        return Span(start: mark.start, end: mark.end)
    }

    /// Resolve a scalar value based on its style.
    private static func resolve(value: String, style: ScalarStyle) -> Value {
        return .string(value)
    }
}
