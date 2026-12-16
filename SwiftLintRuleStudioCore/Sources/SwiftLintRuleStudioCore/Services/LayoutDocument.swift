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

/// A file as the lines before its first section, then its sections. A `---` that starts the file
/// is one of the lines before, with any comments above it.
struct LayoutDocument {
    var prefix: [String]
    var sections: [LayoutSection]

    /// The lines, ending with a newline whether or not the file did, as `serialize(_:)`'s do.
    var text: String {
        (prefix + sections.flatMap(\.lines)).joined(separator: "\n") + "\n"
    }

    /// Whether a line added after the prefix would start the file, or follow a blank line or `---`.
    var prefixEndsWithBreak: Bool {
        prefix.last.map { LayoutPreservingEdit.isBlank($0) || Self.isStartMarker($0) } ?? true
    }

    /// Nil for anything but a block mapping of unique keys: flow style, several documents, or
    /// CRLF line endings. Anchors and aliases need no check here: a section that uses another's
    /// anchor doesn't parse on its own, so it's regenerated rather than kept. A file with nothing
    /// in it, no more than comments or a `---`, is all prefix.
    init?(_ text: String) {
        guard !text.isEmpty, !text.contains("\r") else { return nil }
        var lines = text.components(separatedBy: "\n")
        if lines.last?.isEmpty == true { lines.removeLast() }
        guard let keyLines = Self.keyLines(in: lines, from: Self.bodyStart(in: lines)) else { return nil }

        // A section starts at the comments directly above its key line.
        let starts = keyLines.enumerated().map { position, keyLine in
            var start = keyLine.index
            let floor = position == 0 ? 0 : keyLines[position - 1].index + 1
            while start > floor, lines[start - 1].hasPrefix("#") {
                start -= 1
            }
            return start
        }

        prefix = Array(lines[0 ..< (starts.first ?? lines.count)])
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

    /// The index after a `---` with only blank lines and comments above it, or 0 without one.
    private static func bodyStart(in lines: [String]) -> Int {
        let first = lines.firstIndex { !LayoutPreservingEdit.isBlank($0) && !$0.hasPrefix("#") }
        guard let first, isStartMarker(lines[first]) else { return 0 }
        return first + 1
    }

    /// Whether `line` is YAML's document start marker, with or without a comment after it.
    private static func isStartMarker(_ line: String) -> Bool {
        line.range(of: #"^---(\s|$)"#, options: .regularExpression) != nil
    }

    /// The top-level `key:` lines from `start` on, or nil if a column-0 line there is anything
    /// else, a key repeats, or there's no such line but something other than comments.
    private static func keyLines(in lines: [String], from start: Int) -> [(index: Int, key: String)]? {
        var keyLines: [(index: Int, key: String)] = []
        for (index, line) in lines.enumerated().dropFirst(start) {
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
        if keyLines.isEmpty {
            let holdsNothing = lines.dropFirst(start).allSatisfy { line in
                line.drop(while: \.isWhitespace).first.map { $0 == "#" } ?? true
            }
            return holdsNothing ? [] : nil
        }
        return Set(keyLines.map(\.key)).count == keyLines.count ? keyLines : nil
    }
}
