import Foundation
import SwiftLintRuleStudioCore

/// The app with a project open, from its start until the user quits it. What it saves outlasts it: the violations in
/// their database, and which projects it knows in its settings.
final class RunningApp {
    let workspaces: WorkspaceManager
    let storage: ViolationStorageActor
    /// SwiftLint's message about `warning_threshold` in the last analysis.
    var warningThresholdError: String?

    init(files: ScenarioFiles, settings: UserDefaults) throws {
        workspaces = WorkspaceManager(userDefaults: settings)
        storage = try ViolationStorageActor(databasePath: files.violations)
    }

    /// Opens the project at `folder`, as Open Workspace… does.
    func open(_ folder: URL) throws {
        try workspaces.openWorkspace(at: folder)
        warningThresholdError = nil
    }
}
