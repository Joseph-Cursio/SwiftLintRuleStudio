//
//  LayoutDocument.swift
//  SwiftLintRuleStudio
//
//  A configuration file as lines grouped by top-level key, for `LayoutPreservingEdit`.
//

import Foundation
import SwiftLintCLISeam

/// One top-level key and the lines that belong to it.
struct LayoutSection {
    let key: String
    /// Column-0 comment lines directly above the key line. In a section to write, all the comments that the
    /// configuration has above the key, those further in or set apart by a blank line too.
    var leading: [String]
    var keyLine: String
    /// The value's lines below the key line.
    var core: [String]
    /// The comments after the value that are further in, so about it, such as an entry that is commented out, with
    /// what is between them.
    var end: [String] = []
    /// Blank lines and column-0 comments after the value, up to the next section.
    var tail: [String]

    var lines: [String] { leading + [keyLine] + core + end + tail }

    /// Gives this section's key the value of `other` as `other` has it, with the comments in and after it.
    mutating func replaceValue(with other: Self) {
        guard let own = LayoutPreservingEdit.colon(in: keyLine),
              let theirs = LayoutPreservingEdit.colon(in: other.keyLine) else { return }
        keyLine = String(keyLine[..<own.lowerBound] + other.keyLine[theirs.lowerBound...])
        core = other.core
        end = other.end
    }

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
    /// line endings other than `\n`. A file with nothing in it, no more than comments or a `---`, is all prefix.
    init?(_ text: String) {
        guard !text.isEmpty, !text.unicodeScalars.contains("\r") else { return nil }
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
        separateEnds(from: lines, keyLines: keyLines.map(\.index))
    }

    /// Takes the comments at the end of each section out of its core. A text of several lines can end with a line that
    /// starts with `#` too, which only the tree tells.
    private mutating func separateEnds(from lines: [String], keyLines: [Int]) {
        guard sections.contains(where: { $0.core.last.map(YAMLConfigurationEngine.startsWithHash) ?? false }),
              let node = try? ConfigurationYAML.compose(text) else { return }
        let texts = YAMLConfigurationEngine.hashLinesOfText(among: lines, holding: node)
        for (position, keyLine) in keyLines.enumerated() {
            let core = sections[position].core
            let first = core.indices.reversed()
                .prefix { index in
                    LayoutPreservingEdit.isBlank(core[index])
                        || YAMLConfigurationEngine.startsWithHash(core[index]) && !texts.contains(keyLine + 1 + index)
                }
                .last { !LayoutPreservingEdit.isBlank(core[$0]) }
            guard let first else { continue }
            sections[position].end = Array(core[first...])
            sections[position].core = Array(core[..<first])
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
