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
        let current = yamlEngine.getConfig()
        var config = current
        let note = try change.apply(to: &config, rules: ruleRegistry.rules)
        let diff = yamlEngine.generateDiff(proposedConfig: config)

        if diff.showsTheSame(as: reviewed) {
            try yamlEngine.save(config: config, createBackup: true)
        } else if diff.before != diff.after || config.turnsOnRuleOffInItsSettings(in: current) {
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

private extension YAMLConfigurationEngine.YAMLConfig {
    /// Whether this turns on a rule that `current` has off in its own settings, as in `force_cast: false`. A diff's
    /// text leaves those settings out, so it doesn't show the change.
    func turnsOnRuleOffInItsSettings(in current: Self) -> Bool {
        current.rules.contains { ruleId, settings in !settings.enabled && rules[ruleId]?.enabled != false }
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
