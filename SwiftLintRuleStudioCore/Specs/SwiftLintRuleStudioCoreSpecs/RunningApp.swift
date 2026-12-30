import Foundation
import Gherkin
import LintStudioCore
import SwiftLintRuleStudioCore

/// The app with a project open, from its start until the user quits it. What it saves outlasts it: the violations in
/// their database, and which projects it knows in its settings.
final class RunningApp {
    let workspaces: WorkspaceManager
    let storage: ViolationStorageActor
    /// SwiftLint's message about `warning_threshold` in the last analysis.
    var warningThresholdError: String?
    /// Where the app's screens say that they changed the `.swiftlint.yml`.
    let changes = NotificationCenter()
    /// What has SwiftLint run without being asked, once a step gives the app a SwiftLint to run.
    private(set) var automaticAnalysis: AutomaticAnalysis?
    /// The SwiftLint it runs.
    private var swiftLint: StandInSwiftLint?

    init(files: ScenarioFiles, settings: UserDefaults) throws {
        workspaces = WorkspaceManager(userDefaults: settings)
        storage = try ViolationStorageActor(databasePath: files.violations)
    }

    /// Has the app run `swiftLint` from now on, when a project is opened and after each change to its file.
    func run(_ swiftLint: StandInSwiftLint, now: DateProvider) {
        self.swiftLint = swiftLint
        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint,
            violationStorage: storage,
            fileTracker: FileTracker(),
            remoteConfigFetches: workspaces.remoteConfigFetches,
            now: now
        )
        automaticAnalysis = AutomaticAnalysis(
            analyzer: analyzer, workspaceManager: workspaces, notifications: changes
        )
        automaticAnalysis?.start()
    }

    /// Returns once SwiftLint isn't running, and says why the last analysis failed, if it did.
    @discardableResult
    func waitForSwiftLint() async throws -> String? {
        let deadline = ContinuousClock.now + .seconds(30)
        while automaticAnalysis?.state == .running {
            guard ContinuousClock.now < deadline else { throw StepFailure("SwiftLint is still running.") }
            await Task.yield()
        }
        if let notCovered = swiftLint?.notCovered { throw StepFailure(notCovered.localizedDescription) }
        guard case .failed(let reason) = automaticAnalysis?.state else { return nil }
        return reason
    }

    /// Opens the project at `folder`, as Open Workspace… does.
    func open(_ folder: URL) throws {
        try workspaces.openWorkspace(at: folder)
        warningThresholdError = nil
    }
}
