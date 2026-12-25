import Foundation
import LintStudioCore
import Yams

public extension YAMLConfigurationEngine {
    /// Comments preserved from YAML content, keyed by the top-level key each
    /// block sits above.
    ///
    /// A multi-line comment block above a key arrives from the preserver as
    /// several `CommentEntry` values that share one `followingKey`. They are
    /// accumulated in file order and returned as a single newline-joined block
    /// so the whole block survives a round-trip — not just its last line.
    ///
    /// A line of a text that starts with `#`, such as one in a `regex: |-`, is no comment.
    ///
    /// Pure: derives entirely from `content`, so ``parse(_:)`` can call it
    /// without touching engine state.
    static func comments(in content: String) -> [String: String] {
        let preserver = YAMLCommentPreserver(yamlContent: blankingHashLinesOfTexts(in: content))
        var blocks: [String: [String]] = [:]
        for entry in preserver.comments {
            guard let key = entry.followingKey else { continue }
            blocks[key, default: []].append(entry.line)
        }
        return blocks.mapValues { $0.joined(separator: "\n") }
    }

    /// The order of top-level YAML keys as they appear in `content`.
    static func keyOrder(in content: String) -> [String] {
        YAMLCommentPreserver(yamlContent: content).keyOrder
    }

    /// Reinsert preserved comments into serialized YAML output.
    ///
    /// Each anchor key's comment block is inserted directly above the top-level
    /// line where that key reappears, as a single unit so a multi-line block keeps
    /// its original top-to-bottom line order.
    ///
    /// A comment keeps its indentation, except below a text on lines of its own
    /// (`regex: |-`). Yams indents by two, so there a comment from a file indented by
    /// four could be deep enough to be part of the text. It moves left to the column of
    /// the line that opens the text, which is out of it.
    ///
    /// Only comments whose anchor key still appears in `yaml` are reinserted.
    /// A key dropped from the config — e.g. a `disabled_rules` list emptied to
    /// `nil` — leaves a stale entry in `config.comments`; filtering against the
    /// keys actually emitted discards that stale comment along with its deleted
    /// key, rather than orphaning it to the end of the file.
    static func reinsertComments(into yaml: String, config: YAMLConfig) -> String {
        guard !config.comments.isEmpty else { return yaml }

        // Drop comments whose anchor key is no longer present in the output.
        let presentKeys = Self.topLevelKeys(in: yaml)
        let liveComments = config.comments
            .filter { presentKeys.contains($0.key) }
            .sorted { $0.key < $1.key }
        guard !liveComments.isEmpty else { return yaml }

        var lines = yaml.components(separatedBy: .newlines)
        var insertions: [(index: Int, block: [String])] = []
        for (key, commentBlock) in liveComments {
            // In column 0, as an indented line that reads like the key may be part of a text.
            guard let targetIdx = lines.firstIndex(where: { line in
                line.hasPrefix(key + ":") || line.hasPrefix("\"\(key)\":")
            }) else { continue }
            let block = commentBlock.components(separatedBy: "\n")
            let deepest = blockScalarColumn(atEndOf: lines[..<targetIdx])
            insertions.append((targetIdx, deepest.map { column in
                block.map { indented($0, atMost: column) }
            } ?? block))
        }

        // Insert in reverse index order so earlier indices stay valid; each
        // block is inserted as a unit, preserving its internal line order.
        for insertion in insertions.sorted(by: { $0.index > $1.index }) {
            lines.insert(contentsOf: insertion.block, at: insertion.index)
        }
        return lines.joined(separator: "\n")
    }

    /// `line`, moved left to `column` if it starts further right.
    private static func indented(_ line: String, atMost column: Int) -> String {
        let content = line.drop { $0 == " " }
        return String(repeating: " ", count: min(column, line.count - content.count)) + content
    }

    /// `content` with a blank line for each line that starts with `#` and is part of a text, whether that is a block
    /// scalar (`|`, `>`) or a text in quotes that goes on over several lines.
    ///
    /// The parser says which those are: with a mark of its own after each `#`, the marks that turn up in the texts it
    /// reads are those of lines in a text. What a comment says it leaves out.
    private static func blankingHashLinesOfTexts(in content: String) -> String {
        var lines = content.components(separatedBy: .newlines)
        let hashLines = lines.indices.filter { lines[$0].trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        guard !hashLines.isEmpty else { return content }
        // A private-use character, which has no meaning to YAML and no place in a config.
        func mark(_ index: Int) -> String { "#\u{E000}\(index)\u{E000}" }

        var marked = lines
        for index in hashLines {
            guard let hash = marked[index].firstIndex(of: "#") else { continue }
            marked[index].replaceSubrange(hash...hash, with: mark(index))
        }
        guard let node = try? Yams.compose(yaml: marked.joined(separator: "\n")) else { return content }
        let texts = scalars(in: node).filter { $0.contains("\u{E000}") }
        for index in hashLines where texts.contains(where: { $0.contains(mark(index)) }) {
            lines[index] = ""
        }
        return lines.joined(separator: "\n")
    }

    /// Every scalar in `node`, keys included.
    private static func scalars(in node: Node) -> [String] {
        switch node {
        case .scalar(let scalar): [scalar.string]
        case .mapping(let mapping): mapping.flatMap { scalars(in: $0.key) + scalars(in: $0.value) }
        case .sequence(let sequence): sequence.flatMap(scalars)
        case .alias: []
        }
    }

    /// The set of top-level mapping keys present in serialized YAML output.
    ///
    /// A top-level key sits at column zero and is neither a comment nor a
    /// sequence item. Mirrors the key-detection rule used by the shared
    /// `YAMLCommentPreserver` so anchor lookups stay consistent.
    private static func topLevelKeys(in yaml: String) -> Set<String> {
        var keys: Set<String> = []
        for line in yaml.components(separatedBy: .newlines) {
            guard !line.hasPrefix(" "), !line.hasPrefix("\t") else { continue }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#"), !trimmed.hasPrefix("-") else { continue }
            guard let colonIndex = trimmed.firstIndex(of: ":") else { continue }
            let key = String(trimmed[trimmed.startIndex..<colonIndex])
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !key.isEmpty { keys.insert(key) }
        }
        return keys
    }
}
