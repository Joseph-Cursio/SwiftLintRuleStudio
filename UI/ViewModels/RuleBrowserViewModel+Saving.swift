//
//  RuleBrowserViewModel+Saving.swift
//  SwiftLintRuleStudio
//
//  Saves the previewed change, or lets it go when another workspace opens
//

import Foundation
import SwiftLintRuleStudioCore

extension RuleBrowserViewModel {
    /// Saves the previewed change to the configuration it was made for, whichever workspace is open by now:
    /// the preview is a whole configuration, and would replace another's.
    func saveBulkChanges() throws {
        guard let diff = bulkDiff, let yamlEngine = previewedEngine else { return }
        try yamlEngine.load()

        // `ConfigDiff` stores the serialized form, so the proposed config is rebuilt by
        // parsing it. That used to mean a temporary directory, a write and a read back.
        let proposedConfig = try YAMLConfigurationEngine.parse(diff.after)

        try yamlEngine.save(config: proposedConfig, createBackup: true)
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
