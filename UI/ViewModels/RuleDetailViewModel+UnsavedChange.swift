//
//  RuleDetailViewModel+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  The open rule's edits, asked about when another workspace opens
//

import SwiftLintRuleStudioCore

extension RuleDetailViewModel: UnsavedChangeHolder {
    var unsavedChange: String? {
        pendingChanges == nil ? nil : rule.name
    }

    func saveUnsavedChange() throws {
        try saveConfiguration()
    }

    func discardUnsavedChange() {
        cancelChanges()
    }
}
