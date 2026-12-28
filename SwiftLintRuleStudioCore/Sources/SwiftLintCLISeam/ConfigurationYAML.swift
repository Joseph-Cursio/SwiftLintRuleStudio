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

/// Lists and mappings in each other to more levels than ``ConfigurationYAML`` reads.
public struct NestingTooDeepError: LocalizedError, CustomStringConvertible {
    let mark: Mark?

    public var description: String {
        let place = mark.map { " at line \($0.line), column \($0.column)" } ?? ""
        return "the value\(place) is inside more than \(ConfigurationYAML.maximumDepth) other lists and mappings, "
            + "and SwiftLint can crash on a config like that"
    }

    public var errorDescription: String? { description }
}

/// Reads a config's YAML as SwiftLint does, except that a key which isn't text is an error, and so is nesting deeper
/// than any config needs.
///
/// YAML lets a list or a mapping be a key, as in `[a, b]: c`. Yams reads that into a tree, but takes every
/// key for text when it makes values of the tree, and ends the process on one that isn't. SwiftLint reads
/// its configs with Yams, so `swiftlint` crashes on such a config, and in the app the app would quit.
///
/// Yams also calls itself once for each level of a list or mapping, to read it, to make values of it and to let go of
/// it. From some 400 levels on, or half as many in a debug build, that overflows the stack of a background thread.
public enum ConfigurationYAML {
    /// The most lists and mappings a value may be inside of. Real configs have a handful.
    static let maximumDepth = 100

    /// The tree `yaml` holds, or nil when it holds nothing. What a merge key (`<<: *base`) brings into a mapping is
    /// in its place.
    ///
    /// - Throws: ``InvalidYAMLError``, ``UnusableKeyError`` or ``NestingTooDeepError``, which say where the problem is.
    public static func compose(_ yaml: String, constructor: Constructor = .default) throws -> Node? {
        let root: Node?
        do {
            root = canNestTooDeep(yaml)
                ? try LargeStack.run { try composeMeasured(yaml, constructor) }
                : try Yams.compose(yaml: yaml, .default, constructor)
        } catch let error as YamlError {
            throw InvalidYAMLError(error)
        }
        if let key = root.flatMap(unusableKey) { throw UnusableKeyError(mark: key.mark) }
        return root.map(withMerged)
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

    /// `node` with the entries of the mappings each merge key names in its place, as Yams has them once it makes values
    /// of a tree: a mapping's own entries go first, then those of an earlier mapping in a list of them. It leaves
    /// out a merge key for anything else. In quotes `<<` is a key like any other.
    private static func withMerged(_ node: Node) -> Node {
        switch node {
        case .mapping(var mapping):
            for index in mapping.indices { mapping[index].value = withMerged(mapping[index].value) }
            guard mapping.contains(where: { isMergeKey($0.key) }) else { return .mapping(mapping) }
            // By their text, as `1` and `'1'` are one key once they are values.
            var seen = Set(mapping.map(\.key).filter { !isMergeKey($0) }.map(\.string))
            let entries = mapping.flatMap { key, value -> [(Node, Node)] in
                guard isMergeKey(key) else { return [(key, value)] }
                let merged = value.mapping.map { [$0] } ?? value.sequence?.compactMap(\.mapping) ?? []
                return merged.joined().filter { seen.insert($0.key.string).inserted }.map { ($0.key, $0.value) }
            }
            return .mapping(.init(entries, mapping.tag, mapping.style, mapping.mark))

        case .sequence(var sequence):
            for index in sequence.indices { sequence[index] = withMerged(sequence[index]) }
            return .sequence(sequence)

        case .scalar, .alias:
            return node
        }
    }

    private static func isMergeKey(_ key: Node) -> Bool {
        Resolver.default.resolveTag(of: key) == .merge
    }

    /// Whether `yaml` has enough of the characters that start a list or a mapping, or an entry of one, to go too deep.
    /// Most texts the app reads are a few lines, and don't need a thread to find out.
    private static func canNestTooDeep(_ yaml: String) -> Bool {
        yaml.utf8.lazy.filter { "[{-?:".utf8.contains($0) }.count > maximumDepth
    }

    /// The tree is measured, and let go of if it is too deep, on the large stack that read it.
    private static func composeMeasured(_ yaml: String, _ constructor: Constructor) throws -> Node? {
        let root = try Yams.compose(yaml: yaml, .default, constructor)
        if let deep = root.flatMap({ firstNode(in: $0, below: maximumDepth) }) {
            throw NestingTooDeepError(mark: deep.mark)
        }
        return root
    }

    /// The first node inside more than `depth` lists and mappings, `node` included. An alias counts as what it stands
    /// for, so a short text can go deep.
    private static func firstNode(in node: Node, below depth: Int) -> Node? {
        guard depth >= 0 else { return node }
        let children: [Node] = switch node {
        case .mapping(let mapping): mapping.flatMap { [$0.key, $0.value] }
        case .sequence(let sequence): Array(sequence)
        case .scalar, .alias: []
        }
        for child in children {
            if let deep = firstNode(in: child, below: depth - 1) { return deep }
        }
        return nil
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
