import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// What the user has done about projects and unsaved changes, for the steps that ask.
struct Leaving {
    /// What the user will say if the app asks about unsaved changes. Without it, the app isn't expected to.
    var answer: UnsavedChanges.Answer?
    /// The app's last question: the changes it named, and the project.
    var question: (changes: [String], project: String)?
    /// Why a change couldn't be saved.
    var failure: (any Error)?
    /// The folder the app wouldn't open, and what it said, until a step asks.
    var refused: (folder: String, message: String)?
    /// Whether the user has quit the app and not started it again.
    var hasQuit = false
    /// The rule Rule Detail shows, if the user has changed it. The app keeps the change once another rule is shown, so
    /// nothing here does.
    var pane: UnsavedEdit?
    /// The repair being previewed.
    var preview: UnsavedEdit?
}

/// Opening projects and leaving them.
extension RuleStudioWorld {
    // MARK: - The app

    /// The app, started if the scenario hasn't yet, with no project open.
    private func launchedApp() throws -> RunningApp {
        try requireNothingRefused()
        try requireRunning()
        if let runningApp { return runningApp }
        return try launch()
    }

    /// An app the user has quit can do nothing, so the step fails.
    func requireRunning() throws {
        guard !leaving.hasQuit else {
            throw StepFailure("The app isn't running: the user has quit it.")
        }
    }

    /// Starts the app, with no project open. Every step that needs it running goes through here, so it always asks
    /// about unsaved changes.
    func launch() throws -> RunningApp {
        let app = try RunningApp(files: files, settings: settings)
        let unsaved = app.workspaces.unsavedChanges
        unsaved.ask = { [weak self] changes, workspace, _ in
            self?.leaving.question = (changes, workspace.name)
            return self?.leaving.answer ?? .cancel
        }
        unsaved.showFailure = { [weak self] error, _ in self?.leaving.failure = error }
        runningApp = app
        return app
    }

    /// Does what may have the app ask about unsaved changes, giving `answer`. The app has to ask if there is one, and
    /// must not if there isn't. A change it couldn't save is kept as a refusal, for the step that asks about it.
    private func leave(answering answer: UnsavedChanges.Answer?, _ body: () throws -> Void) throws {
        leaving.answer = answer
        leaving.question = nil
        leaving.failure = nil
        defer { leaving.answer = nil }
        try body()
        if answer == nil, let question = leaving.question {
            throw StepFailure("The app asked about unsaved changes: \(question.changes.joined(separator: ", ")).")
        }
        if answer != nil, leaving.question == nil {
            throw StepFailure("The app asked nothing, so there was nothing to answer.")
        }
        try takeSavedFile()
        if let failure = leaving.failure {
            try change { throw failure }
        }
    }

    /// Takes the .swiftlint.yml as the app left it, if it wrote it.
    private func takeSavedFile() throws {
        guard let text = try? String(contentsOf: files.config, encoding: .utf8) else { return }
        if try config == nil || config != YAMLConfigurationEngine.parse(text) {
            try readBack()
        }
    }

    // MARK: - Opening and quitting

    /// `When the user opens …`.
    func open(_ folder: String, answering answer: UnsavedChanges.Answer? = nil) throws {
        let app = try launchedApp()
        let before = app.workspaces.currentWorkspace
        try leave(answering: answer) {
            do {
                try app.open(files.folder(named: folder))
            } catch let error as WorkspaceError {
                leaving.refused = (folder, error.localizedDescription.components(separatedBy: "\n")[0])
            }
        }
        // The screens of a project go with it.
        if app.workspaces.currentWorkspace != before {
            closeScreens(of: app)
        }
    }

    /// `When the user quits the app`.
    func quit(answering answer: UnsavedChanges.Answer? = nil) throws {
        let app = try launchedApp()
        try leave(answering: answer) {
            guard app.workspaces.canQuit() else { return }
            closeScreens(of: app)
            runningApp = nil
            leaving.hasQuit = true
        }
    }

    /// `When the user starts the app again`.
    func start() throws {
        guard leaving.hasQuit else {
            throw StepFailure("The app is running already: the user hasn't quit it.")
        }
        leaving.hasQuit = false
        _ = try launchedApp()
    }

    /// The name of the open project, or nil.
    func openProjectName() throws -> String? {
        try launchedApp().workspaces.currentWorkspace?.name
    }

    /// `Then the app can't open …`. Asking lets the scenario go on.
    func takeRefusedFolder() throws -> (folder: String, message: String) {
        guard let refused = leaving.refused else {
            throw StepFailure("The app opened every folder.")
        }
        leaving.refused = nil
        return refused
    }

    /// Whether the app opens a folder with only `file` in it. An app of its own answers, so no project stays open.
    func opensFolder(withOnly file: String) throws -> Bool {
        let name = "Candidate-\(UUID().uuidString)"
        let written = try files.write("", to: "../\(name)/\(file)")
        defer { try? FileManager.default.removeItem(at: files.folder(named: name)) }
        try expect(FileManager.default.fileExists(atPath: written.path), "\(file) can't be written.")
        do {
            try WorkspaceManager(userDefaults: ScenarioSettings()).openWorkspace(at: files.folder(named: name))
            return true
        } catch WorkspaceError.notASwiftProject {
            return false
        }
    }

    // MARK: - Recent Workspaces

    func recentWorkspaces() throws -> [String] {
        try launchedApp().workspaces.recentWorkspaces.map(\.name)
    }

    /// `When the user removes … from Recent Workspaces`.
    func removeFromRecent(_ name: String) throws {
        let workspaces = try workspacesShowingRecent()
        guard let workspace = workspaces.recentWorkspaces.first(where: { $0.name == name }) else {
            throw StepFailure("Recent Workspaces doesn't list \(name).")
        }
        workspaces.removeFromRecentWorkspaces(workspace)
    }

    /// `When the user clears Recent Workspaces`.
    func clearRecent() throws {
        try workspacesShowingRecent().clearRecentWorkspaces()
    }

    /// The list can be changed only where the app shows it, before a project is open.
    private func workspacesShowingRecent() throws -> WorkspaceManager {
        let workspaces = try launchedApp().workspaces
        guard workspaces.currentWorkspace == nil else {
            throw StepFailure("The app shows Recent Workspaces only while no project is open.")
        }
        return workspaces
    }

    // MARK: - Creating the .swiftlint.yml

    /// Whether the app offers to create the open project's .swiftlint.yml.
    func offersToCreateConfig() throws -> Bool {
        let workspaces = try launchedApp().workspaces
        guard workspaces.currentWorkspace != nil else {
            throw StepFailure("The app has no project open.")
        }
        return workspaces.configFileMissing
    }

    /// `When the user creates the default .swiftlint.yml`.
    func createDefaultConfig() throws {
        guard try offersToCreateConfig() else {
            throw StepFailure("The app doesn't offer to create the .swiftlint.yml, since there is one.")
        }
        try launchedApp().workspaces.createDefaultConfigFile()
        try takeSavedFile()
    }

    // MARK: - Custom rules

    /// The custom rules the warning above the open project's sections names.
    func customRulesWarnedAbout() throws -> [CustomRuleConflict] {
        let rules = try requireKnownRules()
        let workspaces = try launchedApp().workspaces
        guard workspaces.currentWorkspace != nil else {
            throw StepFailure("The app has no project open.")
        }
        workspaces.checkConfigRuleLists()
        return workspaces.customRuleConflicts(with: rules)
    }

    /// `When the user dismisses the warning about custom rules`.
    func dismissCustomRuleWarning() throws {
        let conflicts = try customRulesWarnedAbout()
        guard !conflicts.isEmpty else {
            throw StepFailure("The app warns about no custom rule, so there is nothing to dismiss.")
        }
        try launchedApp().workspaces.dismiss(conflicts)
    }

    // MARK: - Unsaved changes

    /// `When the user turns … the … rule …, without saving`, in Rule Detail. A rule that is so already fails the step.
    func edit(_ rule: SwiftLintRuleStudioCore.Rule, turningOn turnsOn: Bool) throws {
        let app = try launchedApp()
        let current = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: openConfig(in: app))
        guard RuleEnablementResolver.isRuleEnabled(rule, config: current) != turnsOn else {
            throw StepFailure("The app shows \(rule.id) as \(turnsOn ? "on" : "off") already.")
        }
        let unsaved = app.workspaces.unsavedChanges
        guard !unsaved.contains(where: { $0.unsavedChange == rule.name }) else {
            throw StepFailure("\(rule.name) has an unsaved change already.")
        }
        let edit = UnsavedEdit(named: rule.name) { [weak self] in
            try self?.saveToOpenProject { config in
                if turnsOn {
                    config.turnOnRule(rule.id, kind: RuleListKind(rule))
                } else {
                    try config.turnOffRules([rule.id]) { _ in RuleListKind(rule) }
                }
                try config.checkLinkedConfigs(allow: [rule], enabled: turnsOn)
            }
        }
        leavePane(in: app)
        leaving.pane = edit
        unsaved.watch(edit, saved: .last)
    }

    /// `When the user saves the change to …`, in Rule Detail, which goes on showing the rule.
    func saveEdit(of rule: String) throws {
        try requireNothingRefused()
        guard let pane = leaving.pane, pane.unsavedChange == rule else {
            throw StepFailure("Rule Detail has no unsaved change to \(rule).")
        }
        try change { try pane.saveUnsavedChange() }
        try takeSavedFile()
    }

    /// `When the user previews the repair, without saving`.
    func previewRepair() throws {
        let app = try launchedApp()
        let current = try YAMLConfigurationEngine.loadConfig(at: openConfig(in: app))
        guard ConfigRuleListsProblem(current) != nil else {
            throw StepFailure("The app finds nothing to repair in the .swiftlint.yml, so it offers no repair.")
        }
        let preview = UnsavedEdit(named: "the repair of the rule lists") { [weak self] in
            try self?.saveToOpenProject { $0 = $0.normalizedRuleLists() }
        }
        leaving.preview = preview
        app.workspaces.unsavedChanges.watch(preview, saved: .first)
    }

    /// Saves a change to the .swiftlint.yml of whichever project is open now, so one saved too late would go to the
    /// wrong project.
    private func saveToOpenProject(_ body: (inout YAMLConfigurationEngine.YAMLConfig) throws -> Void) throws {
        guard let runningApp else {
            throw StepFailure("The app isn't running, so it can't save.")
        }
        let file = try openConfig(in: runningApp)
        var config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
        try body(&config)
        try YAMLConfigurationEngine.save(config, to: file, backups: backups, now: .fixed(now))
    }

    private func openConfig(in app: RunningApp) throws -> URL {
        guard let file = app.workspaces.currentWorkspace?.configPath else {
            throw StepFailure("The app has no project open.")
        }
        return file
    }

    /// Rule Detail goes on to another rule, or away. A change it has stays with the app.
    private func leavePane(in app: RunningApp) {
        if let pane = leaving.pane {
            app.workspaces.unsavedChanges.unwatch(pane, keepingChange: true)
        }
        leaving.pane = nil
    }

    private func closeScreens(of app: RunningApp) {
        leavePane(in: app)
        if let preview = leaving.preview {
            app.workspaces.unsavedChanges.unwatch(preview)
        }
        leaving.preview = nil
    }
}
