//
//  RuleBrowserViewModel+Saving.swift
//  SwiftLintRuleStudio
//
//  Saves the previewed change, or lets it go when another workspace opens
//

import Foundation
import SwiftLintRuleStudioCore

extension RuleBrowserViewModel {
    /// Saves the previewed change to the configuration it was made for, whichever workspace is open by now.
    ///
    /// The change is made again, to the file as it is, so that what was edited in another app since stays. If
    /// that isn't what was reviewed, it is previewed again instead, and ``OutdatedPreviewError`` thrown.
    func saveBulkChanges() throws {
        guard let reviewed = bulkDiff, let (change, yamlEngine) = previewed else { return }
        try yamlEngine.load()
        var config = yamlEngine.getConfig()
        let note = try change.apply(to: &config, rules: ruleRegistry.rules)
        let diff = yamlEngine.generateDiff(proposedConfig: config)

        if diff.showsTheSame(as: reviewed) {
            try yamlEngine.save(config: config, createBackup: true)
        } else if diff.before != diff.after {
            let outdated = OutdatedPreviewError()
            show(diff, note: [outdated.localizedDescription, note].compactMap(\.self).joined(separator: "\n\n"))
            throw outdated
        }
        // Otherwise the file has the change by now.
        bulkDiff = nil
        isMultiSelectMode = false

        NotificationCenter.default.post(
            name: .ruleConfigurationDidChange,
            object: nil,
            userInfo: ["bulkChange": true]
        )
    }
}

extension RuleBrowserViewModel: UnsavedChangeHolder {
    var unsavedChange: String? {
        bulkDiff == nil ? nil : "the change being previewed"
    }

    func saveUnsavedChange() throws {
        try saveBulkChanges()
    }

    func discardUnsavedChange() {
        bulkDiff = nil
    }
}
