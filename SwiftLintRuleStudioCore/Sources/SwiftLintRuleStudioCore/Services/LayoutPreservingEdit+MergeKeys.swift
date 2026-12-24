//
//  LayoutPreservingEdit+MergeKeys.swift
//  SwiftLintRuleStudio
//
//  Sections that use another's anchor, and a merge key among them (`<<: *shared`), which brings whole sections in.
//

import Foundation

extension LayoutPreservingEdit {
    static let mergeKey = "<<"

    /// What an edit does with a section that uses another's anchor, in the order to try them.
    enum Aliases: CaseIterable {
        /// It stays while its own value does.
        case kept
        /// It stays if it still has its value after the sections above it as they are now. This takes longer to tell.
        case keptWhereRight
        case writtenOut
    }

    /// Whether `section` has `target`'s value in a file with `sections` above it, whose anchors it may use.
    static func holds(
        _ section: LayoutSection,
        valueOf target: LayoutSection,
        after sections: [LayoutSection]
    ) -> Bool {
        let wanted = value(of: target)
        if sameValue(value(of: section), wanted) { return true }
        let text = (sections + [section]).flatMap(\.lines).joined(separator: "\n") + "\n"
        guard let loaded = load(text) as? [String: Any], let current = loaded[section.key] else { return false }
        return sameValue(current, wanted)
    }

    /// The keys that a merge key among the sections of `document`, whose value is `values`, brings into the file, if
    /// each has the same value in `target`; else nil, and the merge key goes.
    static func keysToKeepMerged(
        in document: LayoutDocument,
        holding values: [String: Any],
        target: [String: LayoutSection]
    ) -> Set<String>? {
        // In quotes it is a key like any other, and one of the values.
        guard values[mergeKey] == nil, document.sections.contains(where: { $0.key == mergeKey }) else { return nil }
        let merged = Set(values.keys).subtracting(document.sections.map(\.key))
        let areUnchanged = merged.allSatisfy { key in
            target[key].map { sameValue(value(of: $0), values[key]) } ?? false
        }
        return areUnchanged ? merged : nil
    }
}
