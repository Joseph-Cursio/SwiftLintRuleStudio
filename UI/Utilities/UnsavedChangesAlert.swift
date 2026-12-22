//
//  UnsavedChangesAlert.swift
//  SwiftLintRuleStudio
//
//  Asks what to do with unsaved changes when another workspace is about to open
//

import AppKit
import SwiftLintRuleStudioCore

/// An alert for the whole app rather than a sheet or a dialog of a view: another workspace can be opened from
/// the Dock, and while a sheet is already up.
@MainActor
enum UnsavedChangesAlert {
    /// Makes `unsavedChanges` ask the user. Not in unit tests, where nobody answers.
    static func use(for unsavedChanges: UnsavedChanges) {
        guard !TestGuard.isRunningTests else { return }
        unsavedChanges.ask = ask
        unsavedChanges.showFailure = showFailure
    }

    static func question(about changes: [String], in workspace: String) -> String {
        "Changes to \(workspace) aren't saved yet: \(changes.formatted(.list(type: .and))). "
            + "If you don't save them, they will be lost."
    }

    private static func ask(about changes: [String], in workspace: Workspace) -> UnsavedChanges.Answer {
        let alert = NSAlert()
        alert.messageText = "Save your changes before opening another workspace?"
        alert.informativeText = question(about: changes, in: workspace.name)
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Don't Save").hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .save
        case .alertThirdButtonReturn: return .discard
        default: return .cancel
        }
    }

    private static func showFailure(_ error: any Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Not every change could be saved, so the workspace is still open."
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
