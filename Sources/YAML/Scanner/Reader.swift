import Foundation

/// A character-level reader over a YAML input.
///
/// It detects the encoding from the leading bytes (UTF-8, UTF-16LE/BE and
/// UTF-32LE/BE, each with or without a byte order mark), decodes the input
/// into a string of Unicode scalars, and tracks the current line, column and
/// byte offset so scanner errors can report them.
///
/// The reader is a cursor over `chars`: `peek` looks at the current
/// character, `advance` consumes it, and `readLine` / `readTo` consume runs.
public final class Reader {
    /// The decoded characters (Unicode scalars).
    public let chars: [Character]
    /// Byte offset in the original input of each character (same length as
    /// `chars`). Used to report exact byte offsets in errors.
    public let charByteOffsets: [Int]
    /// The byte length of the original input.
    public let byteLength: Int

    /// Cursor index into `chars`.
    public private(set) var index: Int = 0
    /// Current line (1-based).
    public private(set) var line: Int = 1
    /// Current column (1-based, in characters).
    public private(set) var column: Int = 1

    /// The encoding that was detected.
    public let encoding: Encoding

    /// The byte offset of the current character (or `byteLength` at end).
    public var byteOffset: Int {
        index < charByteOffsets.count ? charByteOffsets[index] : byteLength
    }

    public enum Encoding: Equatable, Sendable {
        case utf8
        case utf16LE
        case utf16BE
        case utf32LE
        case utf32BE
    }

    /// A detected error.
    public enum DecodeError: Error {
        case invalidUTF8
        case invalidUTF16
        case invalidUTF32
    }

    /// Decode `bytes` into a reader, detecting the encoding.
    ///
    /// - Returns: a reader positioned at the first character (after any BOM).
    public static func decode(_ bytes: [UInt8]) throws -> Reader {
        // Detect the encoding from the leading bytes.
        let enc: Encoding
        let bomLength: Int
        if bytes.count >= 4,
           bytes[0] == 0x00, bytes[1] == 0x00, bytes[2] == 0xFE, bytes[3] == 0xFF {
            enc = .utf32BE; bomLength = 4
        } else if bytes.count >= 4,
                  bytes[0] == 0xFF, bytes[1] == 0xFE, bytes[2] == 0x00, bytes[3] == 0x00 {
            enc = .utf32LE; bomLength = 4
        } else if bytes.count >= 2, bytes[0] == 0xFE, bytes[1] == 0xFF {
            enc = .utf16BE; bomLength = 2
        } else if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE {
            enc = .utf16LE; bomLength = 2
        } else if bytes.count >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF {
            enc = .utf8; bomLength = 3
        } else {
            enc = .utf8; bomLength = 0
        }

        let body = Array(bytes[bomLength...])
        let chars: [Character]
        let charByteOffsets: [Int]
        switch enc {
        case .utf8:
            guard let s = String(bytes: body, encoding: .utf8) else {
                throw DecodeError.invalidUTF8
            }
            let cs = Array(s)
            var offsets: [Int] = []
            var off = bomLength
            for c in cs {
                offsets.append(off)
                off += c.utf8.count
            }
            chars = cs
            charByteOffsets = offsets
        case .utf16LE, .utf16BE:
            let cs = try decodeUTF16(body, bigEndian: enc == .utf16BE)
            chars = cs
            var offsets: [Int] = []
            var units = 0
            for c in cs {
                offsets.append(bomLength + units * 2)
                units += c.utf16.count
            }
            charByteOffsets = offsets
        case .utf32LE, .utf32BE:
            let cs = try decodeUTF32(body, bigEndian: enc == .utf32BE)
            chars = cs
            charByteOffsets = zip(cs.indices, cs).map { i, _ in
                bomLength + i * 4
            }
        }

        let reader = Reader(chars: chars, charByteOffsets: charByteOffsets,
                            byteLength: bytes.count, encoding: enc)
        // The BOM, if any, was already stripped from `body`, so the reader
        // starts at the first real character.
        return reader
    }

    private init(chars: [Character], charByteOffsets: [Int],
                 byteLength: Int, encoding: Encoding) {
        self.chars = chars
        self.charByteOffsets = charByteOffsets
        self.byteLength = byteLength
        self.encoding = encoding
    }

    /// The character at the cursor, or `nil` at end of input.
    public func peek() -> Character? {
        guard index < chars.count else { return nil }
        return chars[index]
    }

    /// The character `n` ahead of the cursor (0 = current).
    public func peek(_ n: Int) -> Character? {
        let i = index + n
        guard i >= 0, i < chars.count else { return nil }
        return chars[i]
    }

    /// Consume and return the current character, updating line/column.
    public func advance() -> Character? {
        guard index < chars.count else { return nil }
        let c = chars[index]
        index += 1
        if c == "\n" {
            line += 1
            column = 1
        } else if c == "\r" {
            line += 1
            column = 1
        } else {
            column += 1
        }
        return c
    }

    /// Whether the reader is at end of input.
    public var isAtEnd: Bool { index >= chars.count }

    /// Whether a character is a line break.
    public func isBreak(_ c: Character) -> Bool {
        c == "\n" || c == "\r"
    }

    /// Whether a character is a blank (space or tab).
    public func isBlank(_ c: Character) -> Bool {
        c == " " || c == "\t"
    }

    /// Whether a character is a blank or line break.
    public func isBlankOrBreak(_ c: Character) -> Bool {
        isBlank(c) || isBreak(c)
    }

    private static func decodeUTF16(_ bytes: [UInt8], bigEndian: Bool) throws -> [Character] {
        guard bytes.count % 2 == 0 else { throw DecodeError.invalidUTF16 }
        var units: [UInt16] = []
        var i = 0
        while i < bytes.count {
            let lo = UInt16(bytes[i])
            let hi = UInt16(bytes[i + 1])
            i += 2
            units.append(bigEndian ? (hi << 8) | lo : (lo << 8) | hi)
        }
        // Validate surrogate pairing before decoding.
        var j = 0
        while j < units.count {
            let u = units[j]
            if (0xD800...0xDBFF).contains(u) {
                guard j + 1 < units.count, (0xDC00...0xDFFF).contains(units[j + 1]) else {
                    throw DecodeError.invalidUTF16
                }
                j += 2
            } else if (0xDC00...0xDFFF).contains(u) {
                throw DecodeError.invalidUTF16
            } else {
                j += 1
            }
        }
        return Array(String(utf16CodeUnits: units, count: units.count))
    }

    private static func decodeUTF32(_ bytes: [UInt8], bigEndian: Bool) throws -> [Character] {
        guard bytes.count % 4 == 0 else { throw DecodeError.invalidUTF32 }
        var scalars: [Unicode.Scalar] = []
        scalars.reserveCapacity(bytes.count / 4)
        var i = 0
        while i < bytes.count {
            let b0 = UInt32(bytes[i])
            let b1 = UInt32(bytes[i + 1])
            let b2 = UInt32(bytes[i + 2])
            let b3 = UInt32(bytes[i + 3])
            i += 4
            let unit: UInt32 = bigEndian
                ? (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
                : (b3 << 24) | (b2 << 16) | (b1 << 8) | b0
            // Unicode.Scalar rejects surrogates and out-of-range values.
            guard let scalar = Unicode.Scalar(unit) else {
                throw DecodeError.invalidUTF32
            }
            scalars.append(scalar)
        }
        return scalars.map { Character($0) }
    }
}
