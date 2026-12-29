//
//  UnsavedChangesAlert.swift
//  SwiftLintRuleStudio
//
//  Asks what to do with unsaved changes when another workspace is about to open, or the app to quit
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
        unsavedChanges.finishEditing = { NSApp.windows.forEach { $0.makeFirstResponder(nil) } }
    }

    /// The app delegate's answer to quitting, once the user has been asked about what `workspaceManager` has
    /// unsaved.
    static func replyToQuitting(_ workspaceManager: WorkspaceManager?) -> NSApplication.TerminateReply {
        workspaceManager?.canQuit() == false ? .terminateCancel : .terminateNow
    }

    static func title(for departure: UnsavedChanges.Departure) -> String {
        switch departure {
        case .openingAnotherWorkspace: "Save your changes before opening another workspace?"
        case .quitting: "Save your changes before quitting?"
        }
    }

    /// The question's text, with the notice for the configuration at `configPath` when that is a link.
    static func question(about changes: [String], in workspace: String, configPath: URL? = nil) -> String {
        let question = "Changes to \(workspace) aren't saved yet: \(changes.formatted(.list(type: .and))). "
            + "If you don't save them, they will be lost."
        return [question, SharedConfigNotice.text(for: configPath)].compactMap(\.self).joined(separator: "\n\n")
    }

    private static func ask(
        about changes: [String], in workspace: Workspace, before departure: UnsavedChanges.Departure
    ) -> UnsavedChanges.Answer {
        let alert = NSAlert()
        alert.messageText = title(for: departure)
        alert.informativeText = question(
            about: changes,
            in: workspace.name,
            configPath: workspace.configPath
        )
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

    private static func showFailure(_ error: any Error, departure: UnsavedChanges.Departure) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = switch departure {
        case .openingAnotherWorkspace: "Not every change could be saved, so the workspace is still open."
        case .quitting: "Not every change could be saved, so the app is still open."
        }
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
