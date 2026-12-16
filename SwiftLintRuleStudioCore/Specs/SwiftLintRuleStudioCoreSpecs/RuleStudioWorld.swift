import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// What one scenario has set up. Each scenario gets its own, and nothing in it is shared, so scenarios can run in
/// parallel.
final class RuleStudioWorld {
    /// The text of the .swiftlint.yml: what `Given the .swiftlint.yml:` wrote, until the app saves over it.
    private(set) var text: String?
    /// The same file as the app reads it.
    private(set) var config: YAMLConfigurationEngine.YAMLConfig?
    /// The file as it was before the last change to it, for the change summary.
    private var previous: YAMLConfigurationEngine.YAMLConfig?
    /// The rules the app knows, from `Given SwiftLint has these rules:`.
    private var knownRules: [SwiftLintRuleStudioCore.Rule] = []
    /// The projects Compare Configs is given, left one first.
    private var projects: [(name: String, yaml: String)] = []
    /// Why the app refused the last change, until a step asks. No other step runs before one does.
    private var refusal: YAMLConfigError?

    /// `nonisolated` because the scenario runner makes each world off the main actor.
    nonisolated init() {
        // Every scenario starts with nothing set up.
    }

    /// `Given the .swiftlint.yml:`. A file the app can't read fails the step, saying why.
    func write(_ yaml: String) throws {
        do {
            config = try YAMLConfigurationEngine.parse(yaml)
            text = yaml
        } catch {
            throw StepFailure("The app can't read the .swiftlint.yml: \(error.localizedDescription)")
        }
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
        let current = try requireConfig()
        guard let previous else {
            throw StepFailure("The .swiftlint.yml hasn't changed, so there is no change summary.")
        }
        let diff = YAMLConfigurationEngine.diff(from: previous, to: current)
        guard let changes = try diff.knowing(requireKnownRules()).changes else {
            throw StepFailure("The app has no change summary for this change.")
        }
        return changes
    }

    /// What Compare Configs says about the two projects.
    func comparison() throws -> ConfigComparisonResult {
        guard projects.count == 2 else {
            throw StepFailure("Compare Configs compares two projects, and the scenario has \(projects.count).")
        }
        let rules = try requireKnownRules()
        return try inTemporaryFolder { folder in
            let files = try projects.enumerated().map { index, project in
                let file = folder.appendingPathComponent("\(index).yml")
                try project.yaml.write(to: file, atomically: true, encoding: .utf8)
                return file
            }
            return try ConfigComparisonService().compare(
                config1: files[0],
                label1: projects[0].name,
                config2: files[1],
                label2: projects[1].name,
                knownRules: rules
            )
        }
    }

    /// The rules the app knows. Without them it would guess each rule's kind, so a step that needs them fails.
    private func requireKnownRules() throws -> [SwiftLintRuleStudioCore.Rule] {
        guard !knownRules.isEmpty else {
            throw StepFailure("The app knows no rules yet: the scenario needs \"Given SwiftLint has these rules:\".")
        }
        return knownRules
    }

    /// `When the app repairs the file`. What Review Fix… does once the preview is accepted.
    func repair() throws {
        let current = try requireConfig()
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
        var changed = try requireConfig()
        guard !RuleEnablementResolver.isRuleEnabled(rule, config: changed) else {
            throw StepFailure("The app shows \(rule.id) as on already, so it can't be turned on.")
        }
        try change {
            changed.turnOnRule(rule.id, kind: RuleListKind(rule))
            try save(changed)
        }
    }

    /// `When the user turns off …`, for one rule or several together. A rule that is off already fails the step.
    func turnOff(_ rules: [SwiftLintRuleStudioCore.Rule]) throws {
        var changed = try requireConfig()
        for rule in rules where !RuleEnablementResolver.isRuleEnabled(rule, config: changed) {
            throw StepFailure("The app shows \(rule.id) as off already, so it can't be turned off.")
        }
        let kinds = Dictionary(rules.map { ($0.id, RuleListKind($0)) }) { first, _ in first }
        try change {
            try changed.turnOffRules(rules.map(\.id)) { kinds[$0] ?? .standard }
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
    private func change(_ body: () throws -> Void) throws {
        do {
            try body()
        } catch let error as YAMLConfigError {
            refusal = error
        }
    }

    /// Saves `changed` over the file as the app does, then reads the file back.
    private func save(_ changed: YAMLConfigurationEngine.YAMLConfig) throws {
        let saved = try inTemporaryFolder { folder in
            let file = folder.appendingPathComponent(".swiftlint.yml")
            try text?.write(to: file, atomically: true, encoding: .utf8)
            try YAMLConfigurationEngine.save(changed, to: file, createBackup: false)
            return try String(contentsOf: file, encoding: .utf8)
        }
        try replace(with: saved)
    }

    /// Runs `body` with a folder of its own, removed afterwards.
    private func inTemporaryFolder<Result>(_ body: (URL) throws -> Result) throws -> Result {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuleStudioSpecs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder)
    }

    /// The file as the app reads it, for a step that needs one. A refusal no step has asked about fails the step, so a
    /// scenario can't go on as if the change had been made.
    func requireConfig() throws -> YAMLConfigurationEngine.YAMLConfig {
        if let refusal {
            throw StepFailure("The app refused the change: \(refusal.localizedDescription)")
        }
        guard let config else {
            throw StepFailure("No .swiftlint.yml yet: a scenario starts with \"Given the .swiftlint.yml:\".")
        }
        return config
    }
}
