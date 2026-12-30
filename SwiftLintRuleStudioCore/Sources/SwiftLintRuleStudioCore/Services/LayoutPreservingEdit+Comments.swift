//
//  LayoutPreservingEdit+Comments.swift
//  SwiftLintRuleStudio
//
//  The sections of a file that come and go, and the comments above them.
//

import Foundation
import SwiftLintCLISeam

extension LayoutPreservingEdit {
    /// The comment at the end of `line`, a `key: value` on its own, with the space before it. Empty without one, and
    /// when the value goes on below in quotes or braces, where the line alone doesn't say what is a comment.
    ///
    /// A `#` in quotes starts no comment, so it is the first one that can go without a change to the value.
    static func endComment(of line: String) -> String {
        // An alias has no value without the line its anchor is on. Its name has no spaces.
        if let colon = colon(in: line),
           let alias = line[colon.upperBound...].range(of: #"^\s*\*\S+"#, options: .regularExpression) {
            let rest = line[alias.upperBound...]
            return rest.drop(while: \.isWhitespace).hasPrefix("#") ? String(rest) : ""
        }
        guard line.contains("#"), let value = load(line) else { return "" }
        for hash in line.indices where line[hash] == "#" {
            let before = line[..<hash]
            let kept = before.reversed().drop(while: \.isWhitespace).count
            guard kept > 0, kept < before.count else { continue }
            let start = line.index(line.startIndex, offsetBy: kept)
            if let rest = load(String(line[..<start])), sameValue(rest, value) {
                return String(line[start...])
            }
        }
        return ""
    }

    /// Whether `yaml` is a configuration with no settings: `{}`, or a file with nothing in it.
    static func isEmptyConfiguration(_ yaml: String) -> Bool {
        (try? YAMLConfigurationEngine.parse(yaml)) == YAMLConfigurationEngine.YAMLConfig()
    }

    /// The sections of `regenerated`, which has no comments, each below the one that `comments` has for its key.
    static func sections(of regenerated: String, below comments: [String: String]) -> [LayoutSection]? {
        // An empty configuration is regenerated as `{}`, which has no sections.
        if isEmptyConfiguration(regenerated) { return [] }
        return LayoutDocument(regenerated)?.sections.map { section in
            var section = section
            section.leading = comments[section.key]?.components(separatedBy: "\n") ?? []
            return section
        }
    }

    /// `added`, the sections that go to the end of the file, with what they take along of the `dropped` ones.
    ///
    /// A rule that gets its new name is the dropped section below that name, and `enabled_rules` is `opt_in_rules`. It
    /// has all the comments above the old one too. Of these, only the ones directly above it leave their place: the
    /// others are about the section before it, or stand on their own.
    static func movingSections(
        _ dropped: [LayoutSection],
        holding values: [String: Any],
        to added: [LayoutSection],
        from existing: String
    ) -> [LayoutSection] {
        guard !dropped.isEmpty, !added.isEmpty,
              let node = try? ConfigurationYAML.compose(existing) else { return added }
        let comments = YAMLConfigurationEngine.comments(in: existing, holding: node)
        return added.map { section in
            var section = section
            let sameKey = dropped.filter { currentKey($0.key) == section.key }
            for old in sameKey {
                guard let above = comments[old.key]?.components(separatedBy: "\n"),
                      let range = section.leading.firstRange(of: above) else { continue }
                section.leading.replaceSubrange(range, with: old.leading)
            }
            // With settings under two old names, the ones of the first, changed to hold the others too.
            if let old = sameKey.first {
                let current = values[old.key] ?? value(of: old)
                section.replaceValue(with: edit(old, holding: current, toMatch: section))
            }
            return section
        }
    }

    /// The key that SwiftLint reads `key` as.
    private static func currentKey(_ key: String) -> String {
        key == "enabled_rules" ? "opt_in_rules" : SwiftLintDeprecations.currentName(of: key)
    }

    /// What's left of a file once it has no sections: its `lines` before the first one, without
    /// the blank lines that set them apart from it if `trimmed`. Nil when they're all blank.
    static func textWithoutSections(_ lines: [String], trimmed: Bool) -> String? {
        guard let last = lines.lastIndex(where: { !isBlank($0) }) else { return nil }
        return (trimmed ? lines[...last] : lines[...]).joined(separator: "\n") + "\n"
    }
}
