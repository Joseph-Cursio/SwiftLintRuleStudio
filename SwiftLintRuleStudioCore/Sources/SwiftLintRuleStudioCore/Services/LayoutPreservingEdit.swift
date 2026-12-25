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
    /// `aliases` says which sections that use another's anchor are regenerated whatever they hold.
    static func text(
        editing existing: String,
        toMatch regenerated: String,
        aliases: Aliases = .kept
    ) -> String? {
        // An empty configuration is regenerated as `{}`, which has no sections.
        let target = isEmptyConfiguration(regenerated) ? [] : LayoutDocument(regenerated)?.sections
        guard var document = LayoutDocument(existing), let target else { return nil }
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
        for section in target where !existingKeys.contains(section.key) {
            if separatesSections, let last = sections.indices.last, !sections[last].tail.contains(where: isBlank) {
                sections[last].tail.append("")
            }
            sections.append(section)
        }
        document.sections = sections
        return document.text
    }

    /// What's left of a file once it has no sections: its `lines` before the first one, without
    /// the blank lines that set them apart from it if `trimmed`. Nil when they're all blank.
    private static func textWithoutSections(_ lines: [String], trimmed: Bool) -> String? {
        guard let last = lines.lastIndex(where: { !isBlank($0) }) else { return nil }
        return (trimmed ? lines[...last] : lines[...]).joined(separator: "\n") + "\n"
    }

    /// `section`, whose value is `current`, changed as little as possible to hold `target`'s value.
    private static func edit(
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
        // Regenerate the value, but keep the comments around it.
        return LayoutSection(
            key: section.key,
            leading: section.leading,
            keyLine: target.keyLine,
            core: target.core,
            tail: section.tail
        )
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
        // A comment directly above a removed item was about that item; left behind, it would
        // read as a note on the next one.
        for index in dropped {
            var above = index - 1
            while above >= 0, content(of: section.core[above]).hasPrefix("#") {
                dropped.insert(above)
                above -= 1
            }
        }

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
    /// of changed settings, dropping removed ones and adding new ones after the last kept one.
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

        var edited = section
        edited.core = spliced(
            section.core,
            keeping: { index, line in
                guard let key = entries.keys[index] else { return line }
                guard let new = newMap[key] else { return nil }
                if let old = oldMap[key], sameValue(old, new) { return line }
                return targetEntries.lines[key].map { entries.indent + $0 }
            },
            adding: targetEntries.order.filter { oldMap[$0] == nil }
                .compactMap { targetEntries.lines[$0].map { entries.indent + $0 } },
            after: entries.keys.keys.filter { newMap[entries.keys[$0] ?? ""] != nil }.max()
        )
        return edited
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
        let text = ([section.keyLine] + section.core + section.tail).joined(separator: "\n") + "\n"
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

    /// Whether `yaml` is a configuration with no settings: `{}`, or a file with nothing in it.
    static func isEmptyConfiguration(_ yaml: String) -> Bool {
        (try? YAMLConfigurationEngine.parse(yaml)) == YAMLConfigurationEngine.YAMLConfig()
    }

    // MARK: - Lines

    /// The key of a top-level `key:` line, unquoted; nil for anything else, such as a flow
    /// mapping or a complex key.
    static func topLevelKey(in line: String) -> String? {
        guard let first = line.first, !"{[?&*!|>%@`".contains(first),
              let colon = line.range(of: #":(\s|$)"#, options: .regularExpression) else { return nil }
        var key = String(line[..<colon.lowerBound]).trimmingCharacters(in: .whitespaces)
        if key.count >= 2, let quote = key.first, quote == "\"" || quote == "'", key.last == quote {
            key = String(key.dropFirst().dropLast())
        }
        return key.isEmpty ? nil : key
    }

    /// Whether a key line leaves its value to the lines below: nothing after the colon but
    /// perhaps a comment.
    private static func opensBlock(_ keyLine: String) -> Bool {
        guard let colon = keyLine.range(of: #":(\s|$)"#, options: .regularExpression) else { return false }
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
