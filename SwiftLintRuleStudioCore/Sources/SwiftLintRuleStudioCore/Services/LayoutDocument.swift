//
//  LayoutDocument.swift
//  SwiftLintRuleStudio
//
//  A configuration file as lines grouped by top-level key, for `LayoutPreservingEdit`.
//

import Foundation

/// One top-level key and the lines that belong to it.
struct LayoutSection {
    let key: String
    /// Column-0 comment lines directly above the key line.
    var leading: [String]
    var keyLine: String
    /// The value's lines below the key line.
    var core: [String]
    /// Blank lines and column-0 comments after the value, up to the next section.
    var tail: [String]

    var lines: [String] { leading + [keyLine] + core + tail }

    /// The comments of `dropped` sections that `target` has above this section's key and this
    /// section doesn't, in `target`'s order: the configuration moved them there, as the repair of
    /// the rule lists and a rule's rename do. A dropped section's other comments go with it.
    func commentsMoved(from dropped: [Self], in target: Self) -> [String] {
        var added = target.leading
        if !leading.isEmpty, let own = added.firstRange(of: leading) {
            added.removeSubrange(own)
        }
        return dropped
            .filter { !$0.leading.isEmpty }
            .compactMap { added.firstRange(of: $0.leading) }
            .sorted { $0.lowerBound < $1.lowerBound }
            .flatMap { added[$0] }
    }

    /// The comments below this section that a blank line sets apart from the next one, so they
    /// aren't about either, with the blank lines around them. They stay when the section goes.
    /// The first blank line is left out where they come `afterBlankLine` already.
    func standaloneComments(afterBlankLine: Bool) -> [String] {
        guard let first = tail.firstIndex(where: { $0.hasPrefix("#") }) else { return [] }
        return Array(afterBlankLine ? tail[first...] : tail[...])
    }
}

/// A file as the lines before its first section, then its sections.
struct LayoutDocument {
    var prefix: [String]
    var sections: [LayoutSection]

    /// The lines, ending with a newline whether or not the file did, as `serialize(_:)`'s do.
    var text: String {
        (prefix + sections.flatMap(\.lines)).joined(separator: "\n") + "\n"
    }

    /// Nil for anything but a block mapping of unique keys: flow style, several documents, or
    /// CRLF line endings. Anchors and aliases need no check here: a section that uses another's
    /// anchor doesn't parse on its own, so it's regenerated rather than kept.
    init?(_ text: String) {
        guard !text.isEmpty, !text.contains("\r") else { return nil }
        var lines = text.components(separatedBy: "\n")
        if lines.last?.isEmpty == true { lines.removeLast() }
        guard let keyLines = Self.keyLines(in: lines) else { return nil }

        // A section starts at the comments directly above its key line.
        let starts = keyLines.enumerated().map { position, keyLine in
            var start = keyLine.index
            let floor = position == 0 ? 0 : keyLines[position - 1].index + 1
            while start > floor, lines[start - 1].hasPrefix("#") {
                start -= 1
            }
            return start
        }

        prefix = Array(lines[0 ..< starts[0]])
        sections = keyLines.enumerated().map { position, keyLine in
            let end = position + 1 < starts.count ? starts[position + 1] : lines.count
            var core = Array(lines[(keyLine.index + 1) ..< end])
            var tail: [String] = []
            while let last = core.last, LayoutPreservingEdit.isBlank(last) || last.hasPrefix("#") {
                tail.insert(core.removeLast(), at: 0)
            }
            return LayoutSection(
                key: keyLine.key,
                leading: Array(lines[starts[position] ..< keyLine.index]),
                keyLine: lines[keyLine.index],
                core: core,
                tail: tail
            )
        }
    }

    /// The top-level `key:` lines, or nil if a column-0 line is anything else or a key repeats.
    private static func keyLines(in lines: [String]) -> [(index: Int, key: String)]? {
        var keyLines: [(index: Int, key: String)] = []
        for (index, line) in lines.enumerated() {
            guard let first = line.first, first != " ", first != "#" else { continue }
            if line.hasPrefix("---") || line.hasPrefix("...") || first == "\t" { return nil }
            if first == "-" {
                // An indentless list item belongs to the key above; one before any key
                // makes the whole document a list.
                guard !keyLines.isEmpty else { return nil }
                continue
            }
            guard let key = LayoutPreservingEdit.topLevelKey(in: line) else { return nil }
            keyLines.append((index, key))
        }
        guard !keyLines.isEmpty, Set(keyLines.map(\.key)).count == keyLines.count else { return nil }
        return keyLines
    }
}
