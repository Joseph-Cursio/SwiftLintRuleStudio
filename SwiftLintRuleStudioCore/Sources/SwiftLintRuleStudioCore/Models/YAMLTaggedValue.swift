//
//  YAMLTaggedValue.swift
//  SwiftLintRuleStudio
//
//  A value in a configuration that its YAML tag makes something else than it looks.
//

import Foundation
import Yams

/// A `!!set`, an `!!omap`, a `!!pairs` or a `!!binary` in a configuration.
///
/// SwiftLint takes a set for a list in some places, such as the `excluded` of `identifier_name`, and rejects it in
/// others, such as the `excluded` of `file_name`. The others it reads nowhere, though without its tag an `!!omap` is a
/// list of blocks, and a `!!binary` a text. So the value goes back to a file with its tag.
nonisolated struct YAMLTaggedValue: Equatable, CustomStringConvertible, NodeRepresentable {
    /// Stands for the tag of a scalar, which Yams doesn't write: see ``writingScalarTags(in:)``. No file has it, as it
    /// is another one each time the app runs.
    private static let binaryMark = "binary-\(UUID().uuidString)-"

    /// Ready to be written. The text of a `!!binary` is the base 64 of its data, however the file has it.
    let node: Node
    /// As a reader sees it in YAML: `!!set {a, b}`, with the entries of a set in the order of the alphabet.
    let description: String

    /// The entries of a set, which are always texts; nil for anything else.
    var setEntries: [String]? {
        node.mapping.map { $0.keys.compactMap(\.string) }
    }

    /// Whether it is an `!!omap` or a `!!pairs` without a block in it. SwiftLint drops all else there, which leaves an
    /// empty list.
    var isEmptyList: Bool {
        node.sequence?.allSatisfy { $0.mapping?.isEmpty ?? true } ?? false
    }

    /// The entries of `value` where SwiftLint takes a set for a list too; nil for anything else than a list or a set.
    static func entries(of value: Any?) -> [Any]? {
        guard let tagged = value as? Self else { return value as? [Any] }
        return tagged.isEmptyList ? [] : tagged.setEntries
    }

    /// The order of a set's entries says nothing, nor do the values Yams allows beside them.
    static func == (lhs: Self, rhs: Self) -> Bool {
        guard let left = lhs.setEntries, let right = rhs.setEntries else { return lhs.node == rhs.node }
        return Set(left) == Set(right)
    }

    /// nil for a list or a mapping whose tag changes nothing. `contents` is its value without the tag.
    @MainActor
    init?(_ node: Node, contents: Any) throws {
        switch (Resolver.default.resolveTag(of: node), node) {
        case (.set, .mapping(let mapping)):
            description = "!!set {" + mapping.keys.compactMap(\.string).sorted().joined(separator: ", ") + "}"

        case (.omap, .sequence):
            description = "!!omap " + AnyCodable(contents).displayText

        case (.pairs, .sequence):
            description = "!!pairs " + AnyCodable(contents).displayText

        default:
            return nil
        }
        self.node = try YAMLConfigurationEngine.keepingTypes(in: node)
    }

    /// nil for a `scalar`, tagged `!!binary`, that isn't base 64. Yams takes that for text.
    init?(binary scalar: Node.Scalar) {
        guard let text = Data.construct(from: scalar)?.base64EncodedString() else { return nil }
        node = Node(text, Tag(.binary))
        description = "!!binary " + text
    }

    func represented() -> Node {
        guard let scalar = node.scalar else { return node }
        return Node(Self.binaryMark + scalar.string, Tag(.implicit), .plain)
    }

    /// `yaml`, which Yams wrote, with the tags it left out.
    static func writingScalarTags(in yaml: String) -> String {
        yaml.replacingOccurrences(of: binaryMark, with: "!!binary ")
    }
}
