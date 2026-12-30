//
//  ConfigChangePreviewSheet.swift
//  SwiftLintRuleStudio
//
//  The sheet that shows a change to the configuration before it is saved
//

import SwiftLintRuleStudioCore
import SwiftUI

private struct ConfigChangePreviewSheet: ViewModifier {
    @Bindable var preview: ConfigChangePreview
    let configPath: URL?
    let saveLabel: String
    let onSaved: () -> Void
    let onFailure: (any Error) -> Void

    func body(content: Content) -> some View {
        content.sheet(item: $preview.diff) { diff in
            // Opens on the full diff, which shows the settings and comments that go, too.
            ConfigDiffPreviewView(
                diff: diff,
                ruleName: ".swiftlint.yml",
                note: preview.note,
                configPath: configPath,
                onSave: save,
                onCancel: preview.cancel,
                selectedView: .full,
                saveLabel: saveLabel,
                showsSave: preview.isNeeded
            )
        }
    }

    private func save() {
        do {
            try preview.save()
            onSaved()
        } catch is OutdatedPreviewError {
            // The preview is still up, and says so.
        } catch {
            // Close the preview first: the alert can't appear over the sheet.
            preview.cancel()
            onFailure(error)
        }
    }
}

extension View {
    /// Shows the change `preview` has, and saves it once the user has reviewed it.
    func previewsConfigChange(
        _ preview: ConfigChangePreview,
        configPath: URL?,
        saveLabel: String = "Save Changes",
        onSaved: @escaping () -> Void = {},
        onFailure: @escaping (any Error) -> Void
    ) -> some View {
        modifier(ConfigChangePreviewSheet(
            preview: preview, configPath: configPath, saveLabel: saveLabel, onSaved: onSaved, onFailure: onFailure
        ))
    }
}
