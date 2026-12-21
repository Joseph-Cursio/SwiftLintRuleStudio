//
//  MigrationAssistantOnlyRulesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Tests for a migration that would empty only_rules
//

@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct MigrationAssistantOnlyRulesTests {

    private let assistant = MigrationAssistant()

    private func makeConfig(onlyRules: [String]) -> YAMLConfigurationEngine.YAMLConfig {
        var config = YAMLConfigurationEngine.YAMLConfig()
        config.onlyRules = onlyRules
        return config
    }

    /// With `only_rules: [inert_defer]`, SwiftLint 0.58.0 runs no rule. Without the list it runs its
    /// default rules.
    @Test("Leaves the last rules in only_rules to the user", arguments: [
        ["inert_defer"], ["inert_defer", "inert_defer"], ["inert_defer", "unused_capture_list"]
    ])
    func testKeepsOnlyRulesItWouldEmpty(onlyRules: [String]) throws {
        var config = makeConfig(onlyRules: onlyRules)
        config.rules = ["inert_defer": RuleConfiguration(enabled: true, severity: .error)]
        config.analyzerRules = ["unused_import"]
        let before = config
        let plan = assistant.detectMigrations(config: config, fromVersion: "0.57.1", toVersion: "0.58.0")
        #expect(plan.autoApplyableSteps.isEmpty)
        let note = try #require(plan.manualSteps.first { $0.description.hasPrefix("only_rules") })
        #expect(note.description.contains(": \(Set(onlyRules).sorted().joined(separator: ", "))."))
        assistant.applyMigration(plan, to: &config)
        #expect(config == before)
    }

    @Test("Removes a rule from only_rules when another is left", arguments: ["force_cast", "variable_name"])
    func testRemovesRuleFromOnlyRulesWithAnother(other: String) {
        var config = makeConfig(onlyRules: ["inert_defer", other])
        let plan = assistant.detectMigrations(config: config, fromVersion: "0.57.1", toVersion: "0.58.0")
        #expect(plan.autoApplyableSteps.map(\.id).contains("remove-inert_defer"))
        assistant.applyMigration(plan, to: &config)
        #expect(config.onlyRules == [other == "variable_name" ? "identifier_name" : other])
    }

    /// The advice for a deprecated rule must not lead to the empty list the removal steps avoid.
    @Test("Advice to drop the last rules in only_rules says to add others first", arguments: [
        (["inert_defer"], "0.54.0", true), (["inert_defer", "force_cast"], "0.54.0", false),
        (["anyobject_protocol", "inert_defer"], "0.57.0", true),
    ])
    func testDeprecatedLastOnlyRules(onlyRules: [String], toVersion: String, warns: Bool) throws {
        let config = makeConfig(onlyRules: onlyRules)
        let plan = assistant.detectMigrations(config: config, fromVersion: "0.53.0", toVersion: toVersion)
        let advice = try #require(plan.manualSteps.first { $0.description.contains("removing 'inert_defer'") })
        #expect(advice.description.contains("Add other rules to only_rules first") == warns)
    }

    /// Dropping a deprecated rule from another list empties nothing.
    @Test("Advice about a rule in another list has no only_rules warning")
    func testDeprecatedElsewhere() throws {
        var config = makeConfig(onlyRules: ["inert_defer"])
        config.analyzerRules = ["unused_capture_list"]
        let plan = assistant.detectMigrations(config: config, fromVersion: "0.53.0", toVersion: "0.54.0")
        let advice = try #require(plan.manualSteps.first { $0.description.contains("'unused_capture_list'") })
        #expect(advice.description.contains("only_rules") == false)
    }

    /// The app reads the file again to apply a plan, so it can differ from the one the plan was made for.
    @Test("A plan made before only_rules lost its other rules doesn't empty it")
    func testOutdatedPlanKeepsOnlyRules() {
        var config = makeConfig(onlyRules: ["inert_defer", "force_cast"])
        let plan = assistant.detectMigrations(config: config, fromVersion: "0.57.1", toVersion: "0.58.0")
        config.onlyRules = ["inert_defer"]
        assistant.applyMigration(plan, to: &config)
        #expect(config.onlyRules == ["inert_defer"])
    }
}
