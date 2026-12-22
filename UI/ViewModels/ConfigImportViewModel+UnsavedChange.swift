//
//  ConfigImportViewModel+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  The import being previewed, asked about when another workspace opens
//

import SwiftLintRuleStudioCore

extension ConfigImportViewModel: UnsavedChangeHolder {
    /// A mode without a diff has no file to compare with, or is refused, which saving says.
    var unsavedChange: String? {
        guard preview != nil, !importComplete else { return nil }
        if let diff, !diff.hasChanges, diff.before == diff.after { return nil }
        return "the import"
    }

    func saveUnsavedChange() throws {
        applyImport()
        if let error { throw error }
    }

    func discardUnsavedChange() {
        preview = nil
    }
}
