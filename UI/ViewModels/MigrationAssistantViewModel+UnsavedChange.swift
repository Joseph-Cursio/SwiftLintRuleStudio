//
//  MigrationAssistantViewModel+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  The migration being previewed, asked about when another workspace opens
//

import SwiftLintRuleStudioCore

extension MigrationAssistantViewModel: UnsavedChangeHolder {
    var unsavedChange: String? {
        previewRewritesConfig && !migrationComplete ? "the migration" : nil
    }

    func saveUnsavedChange() throws {
        applyMigration()
        if let error { throw error }
    }

    func discardUnsavedChange() {
        previewDiff = nil
    }
}
