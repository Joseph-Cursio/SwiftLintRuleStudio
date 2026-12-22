//
//  RuleListsFixViewModel+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  The repair being previewed, asked about when another workspace opens
//

import SwiftLintRuleStudioCore

extension RuleListsFixViewModel: UnsavedChangeHolder {
    var unsavedChange: String? {
        diff == nil ? nil : "the repair of the rule lists"
    }

    func saveUnsavedChange() throws {
        try writeFix()
    }

    func discardUnsavedChange() {
        cancel()
    }
}
