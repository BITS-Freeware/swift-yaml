import Foundation

/// A single scanner token, as defined by the YAML 1.2.2 specification
/// (chapter 10, "Scanner") and the libyaml token set.
///
/// The scanner turns a character stream into a flat sequence of these
/// tokens. The parser (M2) then turns tokens into events.
public enum Token: Equatable, Sendable {
    /// The start of a stream.
    case streamStart
    /// The end of a stream.
    case streamEnd

    /// A `%YAML major.minor` directive.
    case versionDirective(major: Int, minor: Int)
    /// A `%TAG handle prefix` directive.
    case tagDirective(handle: String, prefix: String)

    /// The start of a document (an explicit `---` or the implicit start).
    case documentStart
    /// The end of a document (an explicit `...` or the implicit end).
    case documentEnd

    /// The start of a block mapping.
    case blockMappingStart
    /// The start of a block sequence.
    case blockSequenceStart
    /// The end of a block collection (mapping or sequence). The scanner
    /// emits a single `blockEnd` for every closed indent level, matching
    /// libyaml's single `BLOCK-END` token; the parser (M2) pairs each
    /// `blockEnd` with the most recent unmatched `blockMappingStart` or
    /// `blockSequenceStart`.
    case blockEnd

    /// The start of a flow mapping (`{`).
    case flowMappingStart
    /// The end of a flow mapping (`}`).
    case flowMappingEnd
    /// The start of a flow sequence (`[`).
    case flowSequenceStart
    /// The end of a flow sequence (`]`).
    case flowSequenceEnd

    /// A mapping key indicator (`?`).
    case key
    /// A mapping value indicator (`:`).
    case value
    /// A flow entry (`,`).
    case flowEntry

    /// An alias node (`*anchor`).
    case alias(anchor: String)
    /// An anchor (`&anchor`).
    case anchor(anchor: String)
    /// A tag (`!suffix`, `!handle!suffix`, or a verbatim `<uri>`).
    case tag(handle: String?, suffix: String)

    /// A scalar value with its style.
    case scalar(value: String, style: ScalarStyle)

    /// A block sequence entry (`-`).
    case blockEntry

    /// A scanner error, carrying line and column (1-based) and byte offset.
    case error(message: String, line: Int, column: Int, byteOffset: Int)
}

/// How a scalar was written.
public enum ScalarStyle: Equatable, Sendable {
    /// No quotes; the value is plain.
    case plain
    /// Single-quoted.
    case singleQuoted
    /// Double-quoted.
    case doubleQuoted
    /// Literal block (`|`).
    case literal
    /// Folded block (`>`).
    case folded
}

extension ScalarStyle {
    /// The one-character style marker used in `test.event` lines.
    var marker: String {
        switch self {
        case .plain: return ":"
        case .singleQuoted: return "'"
        case .doubleQuoted: return "\""
        case .literal: return "|"
        case .folded: return ">"
        }
    }
}
