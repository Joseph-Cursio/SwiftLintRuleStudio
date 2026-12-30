import Foundation
import LintStudioCore
import SwiftLintCLISeam
import Yams

public extension YAMLConfigurationEngine {
    /// Comments preserved from YAML content, keyed by the top-level key each
    /// block sits above. One above a key in a rule's settings isn't among them:
    /// nothing says which rule's it was.
    ///
    /// A multi-line comment block above a key is returned as a single
    /// newline-joined block, in file order, so the whole block survives a
    /// round-trip — not just its last line.
    ///
    /// A line that starts with `#` can also be part of a custom rule's `regex: |`.
    /// `node`, the tree `content` holds, tells the two apart.
    ///
    /// Pure: derives entirely from its arguments, so ``parse(_:)`` can call it
    /// without touching engine state.
    internal static func comments(in content: String, holding node: Node) -> [String: String] {
        // Split at both halves of `\r\n`, the lines would be counted twice.
        let lines = content.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
        let texts = hashLinesOfText(among: lines, holding: node)
        let keys = topLevelKeys(in: node)
        var blocks: [String: [String]] = [:]
        for (index, line) in lines.enumerated() where startsWithHash(line) && !texts.contains(index) {
            let below = lines[index...].firstIndex { !startsWithHash($0) && !LayoutPreservingEdit.isBlank($0) }
            guard let key = below.flatMap({ keys[$0] }) else { continue }
            // Written out, the key is at the left edge.
            let indent = line.prefix(while: \.isWhitespace).prefix(key.indent)
            blocks[key.name, default: []].append(String(line.dropFirst(indent.count)))
        }
        return blocks.mapValues { $0.joined(separator: "\n") }
    }

    /// The top-level keys by the index of the line each is on, the first one where a line has several, and how far
    /// in they are: not at the left edge in a file in braces, or one indented as a whole.
    private static func topLevelKeys(in node: Node) -> [Int: (name: String, indent: Int)] {
        guard let mapping = node.mapping else { return [:] }
        var keys: [Int: (name: String, indent: Int)] = [:]
        let first = mapping.keys.first?.mark
        // The braces come before the first key, which can be on their line, and the others further in or out.
        let isInBraces = first?.line != mapping.mark?.line || first?.column != mapping.mark?.column
        for key in mapping.keys {
            guard let name = key.string, let mark = key.mark, keys[mark.line - 1] == nil else { continue }
            // What a merge key brings in is where its anchor is, deeper.
            guard isInBraces || mark.column == first?.column else { continue }
            keys[mark.line - 1] = (name, mark.column - 1)
        }
        return keys
    }

    /// The indices of the lines that start with `#` and are part of a text, not comments.
    ///
    /// Reads the lines once more with a number after each `#`: those of comments aren't in the tree.
    internal static func hashLinesOfText(among lines: [String], holding node: Node) -> Set<Int> {
        let texts = scalars(in: node)
        guard texts.contains(where: { $0.contains("#") }) else { return [] }
        // A character for private use, one that is in no text.
        let used = Set(texts.joined().unicodeScalars)
        let unused = (0xE000...0xF8FF).lazy.compactMap(Unicode.Scalar.init).first { !used.contains($0) }
        guard let mark = unused.map(String.init) else { return [] }
        let numbered = lines.enumerated().map { index, line -> String in
            guard startsWithHash(line), let hash = line.firstIndex(of: "#") else { return line }
            return line[...hash] + "\(mark)\(index)\(mark)" + line[line.index(after: hash)...]
        }
        guard let tree = try? ConfigurationYAML.compose(numbered.joined(separator: "\n")) else { return [] }
        return Set(scalars(in: tree).flatMap { text in
            // Every second part is one between two marks.
            text.components(separatedBy: mark).enumerated().compactMap { $0.isMultiple(of: 2) ? nil : Int($1) }
        })
    }

    internal static func startsWithHash(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("#")
    }

    /// The key of `line` if it is one at the left edge, where the top-level keys are.
    private static func topLevelKey(in line: String) -> String? {
        line.first?.isWhitespace == false ? LayoutPreservingEdit.topLevelKey(in: line) : nil
    }

    /// Every key and value in `node` that isn't a list or a mapping, as the file has it.
    private static func scalars(in node: Node) -> [String] {
        switch node {
        case .scalar(let scalar): [scalar.string]
        case .sequence(let sequence): sequence.flatMap(scalars)
        case .mapping(let mapping): mapping.flatMap { scalars(in: $0.key) + scalars(in: $0.value) }
        case .alias: []
        }
    }

    /// The order of top-level YAML keys as they appear in `content`, without their quotes.
    static func keyOrder(in content: String) -> [String] {
        YAMLCommentPreserver(yamlContent: content).keyOrder.map {
            LayoutPreservingEdit.topLevelKey(in: $0 + ":") ?? $0
        }
    }

    /// Reinsert preserved comments into serialized YAML output.
    ///
    /// Each anchor key's comment block is inserted directly above the line
    /// where that key reappears, as a single unit so a multi-line block keeps
    /// its original top-to-bottom line order. Below a block scalar (`regex: |`), it
    /// goes no deeper than the scalar's key: with the text indented anew, a comment
    /// that followed it could be as deep, and so become part of it.
    ///
    /// Only comments whose anchor key still appears in `yaml` are reinserted.
    /// A key dropped from the config — e.g. a `disabled_rules` list emptied to
    /// `nil` — leaves a stale entry in `config.comments`; that comment goes along
    /// with its deleted key, rather than to the end of the file.
    static func reinsertComments(into yaml: String, config: YAMLConfig) -> String {
        guard !config.comments.isEmpty else { return yaml }

        let lines = yaml.components(separatedBy: .newlines)
        let commented = lines.enumerated().flatMap { index, line -> [String] in
            guard let comment = topLevelKey(in: line).flatMap({ config.comments[$0] }) else { return [line] }
            return comments(comment.components(separatedBy: "\n"), fittingBelow: lines[..<index]) + [line]
        }
        return commented.joined(separator: "\n")
    }

    /// `comments`, no deeper than the key of the block scalar that `lines` end with, if they do.
    internal static func comments(_ comments: [String], fittingBelow lines: ArraySlice<String>) -> [String] {
        let deepest = blockScalarColumn(endingAt: lines) ?? .max
        return comments.map { comment in
            let indent = comment.prefix(while: \.isWhitespace).count
            // In spaces, as YAML allows no tab here.
            return String(repeating: " ", count: min(indent, deepest)) + comment.dropFirst(indent)
        }
    }

    /// The column of the line that opens the block scalar at the end of `lines`, if there is one.
    private static func blockScalarColumn(endingAt lines: ArraySlice<String>) -> Int? {
        lines.reduce(nil) { open, line in
            let trimmed = line.drop { $0 == " " }
            let column = line.count - trimmed.count
            if let open, trimmed.isEmpty || column > open { return open }
            return opensBlockScalar(trimmed) ? column : nil
        }
    }
}
