//
//  TemplateLibraryViewModel+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  The template being previewed, asked about when another workspace opens
//

import SwiftLintRuleStudioCore

extension TemplateLibraryViewModel: UnsavedChangeHolder {
    var unsavedChange: String? {
        previewRewritesConfig ? "the template" : nil
    }

    func saveUnsavedChange() throws {
        try writeTemplate()
    }

    func discardUnsavedChange() {
        cancel()
    }
}
