//
//  LayoutPreservingEdit+Comments.swift
//  SwiftLintRuleStudio
//
//  The sections of a file that come and go, and the comments above them.
//

import Foundation

extension LayoutPreservingEdit {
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

    /// What's left of a file once it has no sections: its `lines` before the first one, without
    /// the blank lines that set them apart from it if `trimmed`. Nil when they're all blank.
    static func textWithoutSections(_ lines: [String], trimmed: Bool) -> String? {
        guard let last = lines.lastIndex(where: { !isBlank($0) }) else { return nil }
        return (trimmed ? lines[...last] : lines[...]).joined(separator: "\n") + "\n"
    }
}
