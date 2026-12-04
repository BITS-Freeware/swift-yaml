import Foundation
import YAML

// Temporary generator: reads each ch 5-8 spec-example in.yaml from the
// vendored suite, runs the scanner, and prints paste-ready test methods.
// Deleted before commit.

let suite = "Tests/Conformance/yaml-test-suite/name"
let fm = FileManager.default

func escape(_ s: String) -> String {
    var out = ""
    for c in s {
        switch c {
        case "\\": out += "\\\\"
        case "\"": out += "\\\""
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default: out.append(c)
        }
    }
    return out
}

func q(_ s: String) -> String {
    return "\"\(escape(s))\""
}

func tokenLiteral(_ t: Token) -> String {
    switch t {
    case .streamStart: return ".streamStart"
    case .streamEnd: return ".streamEnd"
    case .versionDirective(let a, let b): return ".versionDirective(major: \(a), minor: \(b))"
    case .tagDirective(let h, let p): return ".tagDirective(handle: \(q(h)), prefix: \(q(p)))"
    case .documentStart: return ".documentStart"
    case .documentEnd: return ".documentEnd"
    case .blockMappingStart: return ".blockMappingStart"
    case .blockMappingEnd: return ".blockMappingEnd"
    case .blockSequenceStart: return ".blockSequenceStart"
    case .blockSequenceEnd: return ".blockSequenceEnd"
    case .flowMappingStart: return ".flowMappingStart"
    case .flowMappingEnd: return ".flowMappingEnd"
    case .flowSequenceStart: return ".flowSequenceStart"
    case .flowSequenceEnd: return ".flowSequenceEnd"
    case .key: return ".key"
    case .value: return ".value"
    case .flowEntry: return ".flowEntry"
    case .blockEntry: return ".blockEntry"
    case .alias(let a): return ".alias(anchor: \(q(a)))"
    case .anchor(let a): return ".anchor(anchor: \(q(a)))"
    case .tag(let h, let s): return ".tag(handle: \(h.map { q($0) } ?? "nil"), suffix: \(q(s)))"
    case .scalar(let v, let st):
        let style: String
        switch st {
        case .plain: style = "plain"
        case .singleQuoted: style = "singleQuoted"
        case .doubleQuoted: style = "doubleQuoted"
        case .literal: style = "literal"
        case .folded: style = "folded"
        }
        return ".scalar(value: \(q(v)), style: .\(style))"
    case .error(let m, let l, let c, let b):
        return ".error(message: \(q(m)), line: \(l), column: \(c), byteOffset: \(b))"
    }
}

let args = CommandLine.arguments
let chapters: [String]
if args.count > 1 {
    chapters = Array(args[1...])
} else {
    chapters = ["5", "6", "7", "8"]
}

for ch in chapters {
    let prefix = "spec-example-\(ch)-"
    guard let entries = try? fm.contentsOfDirectory(atPath: suite) else { continue }
    let cases = entries.filter { $0.hasPrefix(prefix) && !$0.contains("1-3") }
        .sorted()
    for dir in cases {
        let num = dir.replacingOccurrences(of: "spec-example-", with: "")
            .replacingOccurrences(of: "-", with: "_")
        let inPath = "\(suite)/\(dir)/in.yaml"
        guard let data = fm.contents(atPath: inPath),
              let text = String(data: data, encoding: .utf8) else {
            print("MISSING \(dir)")
            continue
        }
        do {
            let all = try Scanner(text).all()
            let body = Array(all.dropFirst().dropLast())
            print("// MARK: - \(dir)")
            print("func testSpecExample\(num)() throws {")
            print("    let input = \"\(escape(text))\"")
            print("    XCTAssertEqual(try body(input),")
            if body.isEmpty {
                print("                       []")
            } else {
                for (i, t) in body.enumerated() {
                    let open = i == 0 ? "[" : ""
                    let close = i == body.count - 1 ? "]" : ""
                    let comma = i < body.count - 1 ? "," : ""
                    print("                       \(open)\(tokenLiteral(t))\(comma)\(close)")
                }
            }
            print("    )")
            print("}")
            print("")
        } catch {
            print("// MARK: - \(dir)  [ERROR: \(error)]")
            print("func testSpecExample\(num)_error() throws {")
            print("    let input = \"\(escape(text))\"")
            print("    assertError(input)")
            print("}")
            print("")
        }
    }
}
