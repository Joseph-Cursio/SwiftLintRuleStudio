//
//  ConfigChangePreview+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  The change being previewed, asked about when another workspace opens
//

import SwiftLintRuleStudioCore

extension ConfigChangePreview: UnsavedChangeHolder {
    var unsavedChange: String? {
        diff != nil && isNeeded ? name : nil
    }

    func saveUnsavedChange() throws {
        try save()
    }

    func discardUnsavedChange() {
        cancel()
    }
}
