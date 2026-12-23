//
//  ConfigurationYAML.swift
//  SwiftLintRuleStudio
//
//  Reads a config's YAML as SwiftLint does, with an error where that would crash.
//

import Foundation
import Yams

/// A key that is a list or a mapping, which SwiftLint crashes on.
public struct UnusableKeyError: LocalizedError, CustomStringConvertible {
    let mark: Mark?

    public var description: String {
        let place = mark.map { " at line \($0.line), column \($0.column)" } ?? ""
        return "the key\(place) is a list or a mapping, and SwiftLint can only read text as a key"
    }

    public var errorDescription: String? { description }
}

/// Reads a config's YAML as SwiftLint does, except that a key which isn't text is an error.
///
/// YAML lets a list or a mapping be a key, as in `[a, b]: c`. Yams reads that into a tree, but takes every
/// key for text when it makes values of the tree, and ends the process on one that isn't. SwiftLint reads
/// its configs with Yams, so `swiftlint` crashes on such a config, and in the app the app would quit.
public enum ConfigurationYAML {
    /// The tree `yaml` holds, or nil when it holds nothing.
    public static func compose(_ yaml: String, constructor: Constructor = .default) throws -> Node? {
        let root = try Yams.compose(yaml: yaml, .default, constructor)
        if let key = root.flatMap(unusableKey) { throw UnusableKeyError(mark: key.mark) }
        return root
    }

    /// The values `yaml` holds, as SwiftLint's `YamlParser` types them, or nil when it holds nothing.
    /// `expand` fills in the variables in a text.
    ///
    /// YAML takes `yes` for a switch and `0x10`, `1_000` and `1:30` for numbers, but of those SwiftLint makes a
    /// switch only of `true` and `false`, in any case, and a number only of what Swift reads as one. The others
    /// are text to it. Dates and nulls it reads as YAML does.
    public static func load(_ yaml: String, expand: @escaping (String) -> String = \.self) throws -> Any? {
        try compose(yaml, constructor: constructor(expand: expand))?.any
    }

    /// `node`'s value where it is text to SwiftLint, not a number, a switch or nothing at all: see ``load(_:expand:)``.
    public static func text(of node: Node) -> String? {
        constructor(expand: \.self).any(from: node) as? String
    }

    private static func constructor(expand: @escaping (String) -> String) -> Constructor {
        var scalars = Constructor.defaultScalarMap
        scalars[.str] = { expand($0.string) }
        scalars[.bool] = { ["true": true, "false": false][expand($0.string).lowercased()] }
        scalars[.int] = { Int(expand($0.string)) }
        scalars[.float] = { Double(expand($0.string)) }
        return Constructor(scalars)
    }

    /// The first key in `node` that is a list or a mapping.
    private static func unusableKey(in node: Node) -> Node? {
        switch node {
        case .mapping(let mapping):
            for (key, value) in mapping {
                guard key.scalar != nil else { return key }
                if let nested = unusableKey(in: value) { return nested }
            }

        case .sequence(let sequence):
            for item in sequence {
                if let nested = unusableKey(in: item) { return nested }
            }

        case .scalar, .alias:
            break
        }
        return nil
    }
}
