// swift-yaml: a dependency-free Swift library that parses and emits YAML 1.2.2.
//
// The public API is built up milestone by milestone; see ROADMAP.md.

import Foundation

/// The top-level entry points for parsing YAML text into `Value`s.
public enum YAML {
    /// Parse a single YAML document and return its value.
    ///
    /// A stream with no documents, or whose first document is empty,
    /// returns `.null`.
    public static func load(
        _ input: String,
        schema: Schema = .core,
        limits: ComposerLimits = .default
    ) throws -> Value {
        let tokens = try Scanner(input).all()
        let events = try Parser(tokens).parse()
        return try Composer(events, schema: schema, limits: limits).composeSingle()
    }

    /// Parse a YAML stream and return one value per document.
    public static func loadAll(
        _ input: String,
        schema: Schema = .core,
        limits: ComposerLimits = .default
    ) throws -> [Value] {
        let tokens = try Scanner(input).all()
        let events = try Parser(tokens).parse()
        return try Composer(events, schema: schema, limits: limits).compose()
    }
}
