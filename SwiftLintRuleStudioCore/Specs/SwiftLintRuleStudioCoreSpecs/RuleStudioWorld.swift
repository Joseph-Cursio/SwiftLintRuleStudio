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

    /// Saves `changed` over the file as the app does, then reads the file back. The file is in a folder of its own,
    /// removed afterwards.
    private func save(_ changed: YAMLConfigurationEngine.YAMLConfig) throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuleStudioSpecs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try text?.write(to: file, atomically: true, encoding: .utf8)
        try YAMLConfigurationEngine.save(changed, to: file, createBackup: false)
        try write(String(contentsOf: file, encoding: .utf8))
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
