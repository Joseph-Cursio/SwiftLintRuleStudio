//
//  YAMLConfigurationEngine+SaveDiff.swift
//  SwiftLintRuleStudio
//
//  What a save would change in the file, to show before it is saved
//

import Foundation

public extension YAMLConfigurationEngine {
    /// What saving `proposed` over the file at `url` would change: ``diff(from:to:)``, but with the file as it is on
    /// one side, and on the other the text that ``save(_:to:createBackup:keepingLayoutOf:backups:now:)`` would write.
    /// So it shows the comments and the layout, and which of them go.
    ///
    /// `current` is what the file holds. A file that isn't there is an empty text.
    static func diff(
        from current: YAMLConfig,
        to proposed: YAMLConfig,
        savedTo url: URL,
        keepingLayoutOf layoutSource: LayoutSource = .fileBeingReplaced
    ) -> ConfigDiff {
        let diff = diff(from: current, to: proposed)
        let before = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let after = (try? textToSave(proposed, to: url, keepingLayoutOf: layoutSource)) ?? diff.after
        var saved = ConfigDiff(
            addedRules: diff.addedRules,
            removedRules: diff.removedRules,
            modifiedRules: diff.modifiedRules,
            before: before,
            // A save ends the file with a line break. On its own, that is nothing to review.
            after: [before + "\n", before + "\r\n"].contains(after) ? before : after,
            changes: diff.changes
        )
        saved.links = diff.links
        saved.summarized = (diff.before, diff.after)
        return saved
    }

    /// The text a save of `config` to `url` writes.
    internal static func textToSave(
        _ config: YAMLConfig,
        to url: URL,
        keepingLayoutOf layoutSource: LayoutSource
    ) throws -> String {
        let layout: String? = switch layoutSource {
        case .fileBeingReplaced: try? String(contentsOf: url, encoding: .utf8)
        case .text(let text): text
        }
        return try serialize(config, preservingLayoutOf: layout)
    }
}
