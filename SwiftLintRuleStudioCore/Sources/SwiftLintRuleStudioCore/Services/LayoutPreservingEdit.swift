//
//  LayoutPreservingEdit.swift
//  SwiftLintRuleStudio
//
//  Writing a configuration as an edit of the file it replaces.
//

import Foundation
import SwiftLintCLISeam

/// The line-level editing behind `serialize(_:preservingLayoutOf:)`.
enum LayoutPreservingEdit {
    // MARK: - Editing

    /// `existing` with every section edited to hold the value it has in `regenerated`;
    /// sections only `regenerated` has are appended. Nil when either text isn't a plain
    /// block mapping, or when nothing at all would be left.
    ///
    /// `regenerated` has no comments. `comments` are those of the configuration by the key they are above, as
    /// ``YAMLConfigurationEngine/comments(in:holding:)`` finds them. `aliases` says which sections that use
    /// another's anchor are regenerated whatever they hold.
    static func text(
        editing existing: String,
        toMatch regenerated: String,
        comments: [String: String] = [:],
        aliases: Aliases = .kept
    ) -> String? {
        guard var document = LayoutDocument(existing),
              let target = sections(of: regenerated, below: comments) else { return nil }
        let targetSections = Dictionary(uniqueKeysWithValues: target.map { ($0.key, $0) })
        let values = aliases == .writtenOut ? [:] : load(existing) as? [String: Any] ?? [:]
        let merged = aliases == .writtenOut
            ? nil
            : keysToKeepMerged(in: document, holding: values, target: targetSections)
        let existingKeys = Set(document.sections.map(\.key)).union(merged ?? [])
        // Blank lines between sections are the file's style if any section but the last ends
        // with one; new sections follow it.
        let separatesSections = document.sections.dropLast().contains { $0.tail.contains(where: isBlank) }

        let dropped = document.sections.filter { section in
            targetSections[section.key] == nil && !(section.key == mergeKey && merged != nil)
        }
        var sections: [LayoutSection] = []
        for section in document.sections {
            if section.key == mergeKey, merged != nil {
                sections.append(section)
            } else if let wanted = targetSections[section.key] {
                var kept = edit(section, holding: values[section.key] ?? value(of: section), toMatch: wanted)
                if aliases == .keptWhereRight, !holds(kept, valueOf: wanted, after: sections) {
                    kept = edit(section, holding: value(of: section), toMatch: wanted)
                }
                kept.leading += section.commentsMoved(from: dropped, in: wanted)
                sections.append(kept)
            } else if let last = sections.indices.last {
                let endsWithBlankLine = sections[last].tail.last.map(isBlank) ?? false
                sections[last].tail += section.standaloneComments(afterBlankLine: endsWithBlankLine)
            } else {
                document.prefix += section.standaloneComments(afterBlankLine: document.prefixEndsWithBreak)
            }
        }
        if target.isEmpty {
            return textWithoutSections(document.prefix, trimmed: !dropped.isEmpty)
        }
        // What's in a file with no sections isn't about the first one it gets.
        if document.sections.isEmpty, !document.prefixEndsWithBreak {
            document.prefix.append("")
        }
        let added = target.filter { !existingKeys.contains($0.key) }
        for section in movingSections(dropped, holding: values, to: added, from: existing) {
            if separatesSections, let last = sections.indices.last, !sections[last].tail.contains(where: isBlank) {
                sections[last].tail.append("")
            }
            sections.append(section)
        }
        document.sections = sections
        return document.text
    }

    /// `section`, whose value is `current`, changed as little as possible to hold `target`'s value.
    static func edit(
        _ section: LayoutSection,
        holding current: Any,
        toMatch target: LayoutSection
    ) -> LayoutSection {
        let wanted = value(of: target)
        if sameValue(current, wanted) {
            return section
        }
        let candidates = [
            editedList(section, toMatch: target, current: current, wanted: wanted),
            editedMapping(section, toMatch: target, current: current, wanted: wanted),
        ]
        for case let candidate? in candidates where sameValue(value(of: candidate), wanted) {
            return candidate
        }
        // Regenerate the value, but keep the comments around it, the one at the end of its first line too.
        var regenerated = LayoutSection(
            key: section.key,
            leading: section.leading,
            keyLine: target.keyLine + endComment(of: section.keyLine),
            core: target.core,
            end: YAMLConfigurationEngine.comments(section.end, fittingBelow: [target.keyLine] + target.core),
            tail: section.tail
        )
        // A text that goes on below the first line would have the comment in it.
        if !sameValue(value(of: regenerated), wanted) { regenerated.keyLine = target.keyLine }
        return regenerated
    }

    /// A list of scalars, edited by dropping the lines of removed items and adding new items
    /// after the last kept one. Comments between items stay where they are. Nil unless the
    /// kept items stay in order and the new ones come last.
    private static func editedList(
        _ section: LayoutSection,
        toMatch target: LayoutSection,
        current: Any,
        wanted: Any
    ) -> LayoutSection? {
        guard let oldItems = current as? [Any], let newItems = wanted as? [Any],
              opensBlock(section.keyLine),
              target.core.count == newItems.count,
              target.core.allSatisfy({ isListItem(content(of: $0)) }),
              let itemLines = itemLineIndices(in: section.core, holding: oldItems) else { return nil }

        var unmatched = newItems
        var kept: [Any] = []
        var dropped: Set<Int> = []
        for (position, index) in itemLines.enumerated() {
            if let match = unmatched.firstIndex(where: { sameValue($0, oldItems[position]) }) {
                unmatched.remove(at: match)
                kept.append(oldItems[position])
            } else {
                dropped.insert(index)
            }
        }
        guard sameValue(kept + unmatched, newItems) else { return nil }
        dropped = withCommentsAbove(dropped, in: section.core)

        let indent = itemLines.first.map { indentation(of: section.core[$0]) } ?? "  "
        var edited = section
        edited.core = spliced(
            section.core,
            keeping: { index, line in dropped.contains(index) ? nil : line },
            adding: target.core.suffix(unmatched.count).map { indent + content(of: $0) },
            after: itemLines.last { !dropped.contains($0) }
        )
        return edited
    }

    /// A one-level mapping of scalars, such as a rule's settings, edited by replacing the lines
    /// of changed settings, dropping removed ones and adding new ones after the last kept one. The comment
    /// at the end of a changed line stays: it may be about the old value, but nothing would say that it went.
    private static func editedMapping(
        _ section: LayoutSection,
        toMatch target: LayoutSection,
        current: Any,
        wanted: Any
    ) -> LayoutSection? {
        guard let oldMap = current as? [String: Any], let newMap = wanted as? [String: Any],
              oldMap.values.allSatisfy(isScalar), newMap.values.allSatisfy(isScalar),
              opensBlock(section.keyLine),
              let targetEntries = entryLines(in: target.core), targetEntries.lines.count == newMap.count,
              let entries = entryKeys(in: section.core, holding: oldMap) else { return nil }

        let removed = entries.keys.filter { newMap[$0.value] == nil }
        let dropped = withCommentsAbove(Set(removed.keys), in: section.core)
        var edited = section
        edited.core = spliced(
            section.core,
            keeping: { index, line in
                guard !dropped.contains(index) else { return nil }
                guard let key = entries.keys[index], let new = newMap[key] else { return line }
                if let old = oldMap[key], sameValue(old, new) { return line }
                return targetEntries.lines[key].map { entries.indent + $0 + endComment(of: line) }
            },
            adding: targetEntries.order.filter { oldMap[$0] == nil }
                .compactMap { targetEntries.lines[$0].map { entries.indent + $0 } },
            after: entries.keys.keys.filter { newMap[entries.keys[$0] ?? ""] != nil }.max()
        )
        return edited
    }

    /// `removed`, the indices of an item's or a setting's line in `core`, and those of the comments directly above
    /// each. These were about it; left behind, they would read as a note on the next one.
    private static func withCommentsAbove(_ removed: Set<Int>, in core: [String]) -> Set<Int> {
        removed.reduce(into: removed) { indices, index in
            indices.formUnion(core.indices[..<index].reversed().prefix { content(of: core[$0]).hasPrefix("#") })
        }
    }

    /// `core` with each line kept, replaced or dropped (nil) by `keeping`, and `added` inserted
    /// after the line at `insertAfter` — or at the start when there's none.
    private static func spliced(
        _ core: [String],
        keeping: (Int, String) -> String?,
        adding added: [String],
        after insertAfter: Int?
    ) -> [String] {
        var result = insertAfter == nil ? added : []
        for (index, line) in core.enumerated() {
            if let kept = keeping(index, line) {
                result.append(kept)
            }
            if index == insertAfter {
                result.append(contentsOf: added)
            }
        }
        return result
    }

    /// The indices of a list's item lines, if every other line is blank or a comment and the
    /// items are single-line scalars matching `items` in order.
    private static func itemLineIndices(in core: [String], holding items: [Any]) -> [Int]? {
        var indices: [Int] = []
        for (index, line) in core.enumerated() {
            let text = content(of: line)
            if text.isEmpty || text.hasPrefix("#") { continue }
            guard isListItem(text), indices.count < items.count,
                  let parsed = load(text) as? [Any], parsed.count == 1,
                  sameValue(parsed[0], items[indices.count]) else { return nil }
            indices.append(index)
        }
        return indices.count == items.count ? indices : nil
    }

    /// The key of each single-line `key: value` line of a mapping, keyed by line index, and
    /// their shared indentation — if every other line is blank or a comment and the entries
    /// match `mapping`.
    private static func entryKeys(
        in core: [String],
        holding mapping: [String: Any]
    ) -> (keys: [Int: String], indent: String)? {
        var keys: [Int: String] = [:]
        var indent: String?
        for (index, line) in core.enumerated() {
            let text = content(of: line)
            if text.isEmpty || text.hasPrefix("#") { continue }
            guard indent == nil || indent == indentation(of: line),
                  let entry = load(text) as? [String: Any], entry.count == 1, let pair = entry.first,
                  let old = mapping[pair.key], sameValue(pair.value, old) else { return nil }
            indent = indentation(of: line)
            keys[index] = pair.key
        }
        guard let indent, keys.count == mapping.count else { return nil }
        return (keys, indent)
    }

    /// A regenerated mapping's entry lines, unindented, by key and in order.
    private static func entryLines(in core: [String]) -> (lines: [String: String], order: [String])? {
        var lines: [String: String] = [:]
        var order: [String] = []
        for line in core {
            guard let entry = load(content(of: line)) as? [String: Any], entry.count == 1,
                  let key = entry.keys.first else { return nil }
            lines[key] = content(of: line)
            order.append(key)
        }
        return (lines, order)
    }

    // MARK: - Values

    /// A value no other value equals, for a section that doesn't parse.
    private struct Unparseable {}

    /// The value a section gives its key. The line break at its end is part of a text such as `regex: |`, and
    /// the blank lines there are part of one such as `regex: |+`.
    static func value(of section: LayoutSection) -> Any {
        let text = ([section.keyLine] + section.core + section.end + section.tail).joined(separator: "\n") + "\n"
        guard let mapping = load(text) as? [String: Any], let value = mapping[section.key] else {
            return Unparseable()
        }
        return value
    }

    /// `yaml` read the way the engine reads a configuration, so `on` stays a string and a
    /// quoted number stays a string — the reading every edit has to preserve.
    static func load(_ yaml: String) -> Any? {
        guard let node = try? ConfigurationYAML.compose(yaml) else { return nil }
        return try? YAMLConfigurationEngine.nodeToAny(node)
    }

    // MARK: - Lines

    /// The key of a top-level `key:` line, unquoted; nil for anything else, such as a flow
    /// mapping or a complex key.
    static func topLevelKey(in line: String) -> String? {
        guard let first = line.first, !"{[?&*!|>%@`".contains(first),
              let colon = colon(in: line) else { return nil }
        var key = String(line[..<colon.lowerBound]).trimmingCharacters(in: .whitespaces)
        if key.count >= 2, let quote = key.first, quote == "\"" || quote == "'", key.last == quote {
            key = String(key.dropFirst().dropLast())
        }
        return key.isEmpty ? nil : key
    }

    /// The colon after the key of a key line, with the space after it.
    static func colon(in keyLine: String) -> Range<String.Index>? {
        keyLine.range(of: #":(\s|$)"#, options: .regularExpression)
    }

    /// Whether a key line leaves its value to the lines below: nothing after the colon but
    /// perhaps a comment.
    private static func opensBlock(_ keyLine: String) -> Bool {
        guard let colon = colon(in: keyLine) else { return false }
        let rest = keyLine[colon.upperBound...].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty || rest.hasPrefix("#")
    }

    private static func isListItem(_ text: String) -> Bool {
        text == "-" || text.hasPrefix("- ")
    }

    private static func isScalar(_ value: Any) -> Bool {
        !(value is [Any]) && !(value is [String: Any])
    }

    static func isBlank(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace)
    }

    private static func indentation(of line: String) -> String {
        String(line.prefix { $0 == " " })
    }

    private static func content(of line: String) -> String {
        String(line.drop { $0 == " " })
    }
}
