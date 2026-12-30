import Foundation
import Gherkin
import SwiftLintCLISeam
import SwiftLintRuleStudioCore

/// What one scenario has set up. Each scenario gets its own, and nothing in it is shared, so scenarios can run in
/// parallel.
final class RuleStudioWorld {
    /// The scenario's files on disk, the .swiftlint.yml among them.
    private(set) var files = ScenarioFiles()
    /// The .swiftlint.yml as the app reads it: what `Given the .swiftlint.yml:` wrote, until the app saves over it.
    private(set) var config: YAMLConfigurationEngine.YAMLConfig?
    /// The file as it was before the last change to it, for the change summary.
    private(set) var previous: YAMLConfigurationEngine.YAMLConfig?
    /// The rules the app knows, from `Given SwiftLint has these rules:`.
    private(set) var knownRules: [SwiftLintRuleStudioCore.Rule] = []
    /// The projects Compare Configs is given, left one first.
    private var projects: [(name: String, yaml: String)] = []
    /// The SwiftLint the app finds on this Mac, from `Given SwiftLint … is installed`.
    private var installedVersion: String?
    /// Why the app refused the last change, until a step asks. No other step runs before one does.
    private var refusal: YAMLConfigError?
    /// The rules the app left out of the last change because they are off, until a step asks, as for a refusal.
    var leftOut: [String] = []
    /// The config at the URL the user imports, from `Given a config to import:`.
    var configToImport: String?
    /// What the web has at each address, from `Given … has this file:` and the like. Nothing is at any other.
    var answers: [String: StandInWeb.Answer] = [:]
    /// What Import Config shows for the last link fetched.
    var fetched: Fetched?
    /// The project's Swift files, from `Given the project's Swift files break these rules:`.
    var swiftFiles: [StandInSwiftLint.SwiftFile] = []
    /// What SwiftLint prints as a rule's options, by the rule's name, from `Given SwiftLint prints these options …`.
    var printedOptions: [String: String] = [:]
    /// The time by the app's clock, which stands still until a step moves it.
    var now = AppClock.start
    /// What the edition's SwiftLint makes of configs that name each other, from `Given the app is the Explorer
    /// edition`.
    var mutualReferences = MutualReferences.usedOnSomeRuns
    /// Whether macOS lets the app move files to the Trash.
    var trashWorks = true
    /// The app's settings, which outlast it.
    let settings: UserDefaults = ScenarioSettings()
    /// The app, once a step about the violations it keeps needs it running.
    var runningApp: RunningApp?
    /// The git repository the project is in, for Branch Diff. Without a step that makes one, there is none.
    var repository: ScenarioRepository?
    /// What became of the projects and unsaved changes the user left.
    var leaving = Leaving()

    /// `nonisolated` because the scenario runner makes each world off the main actor.
    nonisolated init() {
        // Every scenario starts with nothing set up.
    }

    /// `Given the project is in a temporary folder`, or `… is opened through a symlink`. A project that has files
    /// already fails the step.
    func move(to place: ScenarioFiles.Place) throws {
        let contents = try FileManager.default.contentsOfDirectory(atPath: files.project.path)
        guard contents.isEmpty, runningApp == nil else {
            throw StepFailure("The project has files already: this step comes before those that write them.")
        }
        files = ScenarioFiles(in: place)
    }

    /// `Given the .swiftlint.yml:`. A file the app can't read fails the step, saying why.
    func write(_ yaml: String) throws {
        do {
            config = try YAMLConfigurationEngine.parse(yaml)
        } catch {
            throw StepFailure("The app can't read the .swiftlint.yml: \(error.localizedDescription)")
        }
        try files.write(yaml, to: ".swiftlint.yml")
    }

    /// `Given SwiftLint has these rules:`. Which rules the app knows, and their kinds.
    func know(_ rules: [SwiftLintRuleStudioCore.Rule]) {
        knownRules = rules
    }

    /// `When the .swiftlint.yml becomes:`. A change made in the app or out of it.
    func replace(with yaml: String) throws {
        let current = try requireConfig()
        try write(yaml)
        previous = current
    }

    /// `Given the .swiftlint.yml of …:`. The first project is Compare Configs' left side, the second its right.
    func addProject(named name: String, yaml: String) throws {
        guard projects.count < 2 else {
            throw StepFailure("Compare Configs compares two projects, and the scenario has two already.")
        }
        projects.append((name, yaml))
    }

    /// What the change summary says about the last change, worked out as the preview does before a save.
    func changeSummary() throws -> ConfigChangeSummary {
        guard let changes = try lastChange().changes else {
            throw StepFailure("The app has no change summary for this change.")
        }
        return changes
    }

    /// What **Copy for PR** in that preview, or in Version History, puts on the clipboard.
    func pullRequestComment() throws -> String {
        try PRCommentGenerator().generateMarkdown(from: lastChange())
    }

    private func lastChange() throws -> YAMLConfigurationEngine.ConfigDiff {
        let current = try requireConfig()
        guard let previous else {
            throw StepFailure("The .swiftlint.yml hasn't changed, so there is no change summary.")
        }
        let diff = YAMLConfigurationEngine.diff(
            from: ConfigTreeDiscovery.knowingLinkedRules(previous, at: files.config),
            to: ConfigTreeDiscovery.knowingLinkedRules(current, at: files.config)
        )
        return try diff.knowing(requireKnownRules())
    }

    /// What Compare Configs says about the two projects.
    func comparison() throws -> ConfigComparisonResult {
        guard projects.count == 2 else {
            throw StepFailure("Compare Configs compares two projects, and the scenario has \(projects.count).")
        }
        let rules = try requireKnownRules()
        let configs = try projects.enumerated().map { index, project in
            try files.write(project.yaml, to: "../Compared/\(index).yml")
        }
        return try ConfigComparisonService().compare(
            config1: configs[0],
            label1: projects[0].name,
            config2: configs[1],
            label2: projects[1].name,
            knownRules: rules
        )
    }

    /// `Given SwiftLint … is installed`. The app asks the SwiftLint it runs for its version.
    func install(_ version: String) {
        installedVersion = version
    }

    /// What the Migration Assistant plans when the user gives `version` as the previous one.
    func migrationPlan(from version: String) throws -> MigrationPlan {
        try MigrationAssistant().detectMigrations(
            config: requireConfigKnowingLinkedRules(),
            fromVersion: version,
            toVersion: requireInstalledVersion()
        )
    }

    /// `When the user applies the migration from SwiftLint …`. Every Auto step of the plan, in one save.
    func migrate(from version: String) throws {
        var changed = try requireConfigKnowingLinkedRules()
        let plan = try migrationPlan(from: version)
        guard !plan.autoApplyableSteps.isEmpty else {
            throw StepFailure("The plan has no Auto step, so the app offers nothing to apply.")
        }
        try change {
            MigrationAssistant().applyMigration(plan, to: &changed)
            try save(changed)
        }
    }

    /// What Version Check says about the file and the SwiftLint installed.
    func compatibilityReport() throws -> CompatibilityReport {
        try VersionCompatibilityChecker().checkCompatibility(
            config: requireConfigKnowingLinkedRules(),
            swiftLintVersion: requireInstalledVersion()
        )
    }

    /// `When the user fixes the renamed rule … in Version Check`. What its Fix button does.
    func fixRename(of name: String) throws {
        var changed = try requireConfig()
        guard let rename = try compatibilityReport().renamedRules.first(where: { $0.oldRuleId == name }) else {
            throw StepFailure("Version Check doesn't list \(name) as renamed, so it has no Fix button.")
        }
        try change {
            changed.renameRule(rename.oldRuleId, to: rename.newRuleId)
            try save(changed)
        }
    }

    /// The file with the custom rules and rule lists of the configs it pulls in, as the Rule Browser, Rule Detail, Rule
    /// Audit, Version Check, the Migration Assistant and the Dashboard read it. A step can write those files after this
    /// one, so they are read when they are needed.
    func requireConfigKnowingLinkedRules() throws -> YAMLConfigurationEngine.YAMLConfig {
        try ConfigTreeDiscovery.knowingLinkedRules(requireConfig(), at: files.config)
    }

    /// Why SwiftLint ignores the file, as the app's warning has it.
    func reasonToIgnoreFile() throws -> RootConfigurationProblem? {
        _ = try requireConfig()
        return ConfigTreeDiscovery.problemBeyondRepair(
            at: files.config,
            failedFetch: failedFetch,
            mutualReferences: mutualReferences
        )
    }

    /// The remote config that SwiftLint couldn't fetch when the app last analyzed the project.
    var failedFetch: String? { runningApp?.workspaces.remoteConfigFetches.failure(in: files.project) }

    private func requireInstalledVersion() throws -> String {
        guard let installedVersion else {
            throw StepFailure("No SwiftLint yet: the scenario needs \"Given SwiftLint 0.65.1 is installed\".")
        }
        return installedVersion
    }

    /// The rules the app knows. Without them it would guess each rule's kind, so a step that needs them fails.
    func requireKnownRules() throws -> [SwiftLintRuleStudioCore.Rule] {
        guard !knownRules.isEmpty else {
            throw StepFailure("The app knows no rules yet: the scenario needs \"Given SwiftLint has these rules:\".")
        }
        return knownRules
    }

    /// `When the app repairs the file`. What Review Fix… does once the preview is accepted.
    func repair() throws {
        let current = try requireConfigKnowingLinkedRules()
        guard ConfigRuleListsProblem(current) != nil else {
            throw StepFailure("The app finds nothing to repair in the .swiftlint.yml, so it offers no repair.")
        }
        do {
            try save(current.normalizedRuleLists())
        } catch let error as YAMLConfigError {
            throw StepFailure("The app can't save its repair: \(error.localizedDescription)")
        }
    }

    /// `When the user turns on the … rule …`. A rule that is on already fails the step, since the app would offer to
    /// turn it off.
    func turnOn(_ rule: SwiftLintRuleStudioCore.Rule) throws {
        var changed = try requireConfigKnowingLinkedRules()
        guard !RuleEnablementResolver.isRuleEnabled(rule, config: changed) else {
            throw StepFailure("The app shows \(rule.id) as on already, so it can't be turned on.")
        }
        try change {
            changed.turnOnRule(rule.id, kind: RuleListKind(rule))
            try changed.checkLinkedConfigs(allow: [rule], enabled: true)
            try save(changed)
        }
    }

    /// `When the user turns off …`, for one rule or several together. A rule that is off already fails the step.
    func turnOff(_ rules: [SwiftLintRuleStudioCore.Rule]) throws {
        var changed = try requireConfigKnowingLinkedRules()
        for rule in rules where !RuleEnablementResolver.isRuleEnabled(rule, config: changed) {
            throw StepFailure("The app shows \(rule.id) as off already, so it can't be turned off.")
        }
        let kinds = Dictionary(rules.map { ($0.id, RuleListKind($0)) }) { first, _ in first }
        try change {
            try changed.turnOffRules(rules.map(\.id)) { kinds[$0] ?? .standard }
            try changed.checkLinkedConfigs(allow: rules, enabled: false)
            try save(changed)
        }
    }

    /// `Then the app refuses, since …`, for a refusal `isExpected` accepts. Asking lets the scenario go on.
    func expectRefusal(_ isExpected: (YAMLConfigError) -> Bool) throws {
        guard let refusal else {
            throw StepFailure("The app refused nothing.")
        }
        guard isExpected(refusal) else {
            throw StepFailure("The app refused for another reason: \(refusal.localizedDescription)")
        }
        self.refusal = nil
    }

    /// Makes a change, keeping the app's refusal for the step that asks about it.
    func change(_ body: () throws -> Void) throws {
        do {
            try body()
        } catch let error as YAMLConfigError {
            refusal = error
        }
    }

    /// Saves `changed` over the file as the app does, with a backup, then reads the file back. A preview that shows
    /// something other than what is saved fails the step.
    func save(_ changed: YAMLConfigurationEngine.YAMLConfig) throws {
        try requireRunning()
        let preview = try YAMLConfigurationEngine.diff(from: requireConfig(), to: changed, savedTo: files.config)
        try YAMLConfigurationEngine.save(changed, to: files.config, backups: backups, now: .fixed(now))
        try requireSaved(as: preview)
        try readBack()
    }

    /// Throws unless the file is now what `preview` said it would be.
    func requireSaved(as preview: YAMLConfigurationEngine.ConfigDiff) throws {
        let saved = try String(contentsOf: files.config, encoding: .utf8)
        // The preview leaves out a line break that a save adds at the end, when nothing else changes.
        guard saved == preview.after || saved == preview.after + "\n" else {
            throw StepFailure("The preview showed:\n\(preview.after)\nThe app saved:\n\(saved)")
        }
    }

    /// Takes the file as the app left it on disk. The file before it is kept for the change summary.
    ///
    /// Whichever screen changed it has the app post `change`, which the specs can't reach, so this does it instead.
    func readBack(after change: Notification.Name = .ruleConfigurationDidChange) throws {
        let before = config
        try write(String(contentsOf: files.config, encoding: .utf8))
        previous = before
        runningApp?.changes.post(name: change, object: nil)
    }

    /// The whole file as it is on disk, for a step that compares it.
    func requireText() throws -> String {
        _ = try requireConfig()
        return try String(contentsOf: files.config, encoding: .utf8)
    }

    /// A refusal no step has asked about fails the step, so a scenario can't go on as if the change had been made, or
    /// the folder opened.
    func requireNothingRefused() throws {
        if let refused = leaving.refused {
            throw StepFailure("The app can't open \(refused.folder): \(refused.message)")
        }
        if let refusal {
            throw StepFailure("The app refused the change: \(refusal.localizedDescription)")
        }
        guard leftOut.isEmpty else {
            throw StepFailure("The app left out rules that are off: \(leftOut.joined(separator: ", "))")
        }
    }

    /// The file as the app reads it, for a step that needs one.
    func requireConfig() throws -> YAMLConfigurationEngine.YAMLConfig {
        try requireNothingRefused()
        guard let config else {
            throw StepFailure("No .swiftlint.yml yet: a scenario starts with \"Given the .swiftlint.yml:\".")
        }
        return config
    }
}
