//
//  RetiredRuleNameReuseTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A custom rule may have the name of a rule SwiftLint removed, and is then the
//  rule that name means in a list. SwiftLint 0.65.1 runs `only_rules: [valid_docs]`
//  as the custom rule and turns it off for `disabled_rules: [valid_docs]`.
//

@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct RetiredRuleNameReuseTests {

    private static func config(_ list: String, customRule: String) throws -> YAMLConfigurationEngine.YAMLConfig {
        try YAMLConfigurationEngine.parse("""
            custom_rules:
              \(customRule):
                regex: "TODO"

            """ + list + "\n")
    }

    @Test("A custom rule with a removed or deprecated rule's name is left alone", arguments: [
        ("only_rules: [force_cast, valid_docs]", "valid_docs", "0.65.1"),
        ("only_rules: [valid_docs]", "valid_docs", "0.65.1"),
        ("disabled_rules: [tuple_pattern]", "tuple_pattern", "0.65.1"),
        ("disabled_rules: [inert_defer]", "inert_defer", "0.54.0"),
    ])
    func customRuleIsNotRetired(list: String, customRule: String, version: String) throws {
        let config = try Self.config(list, customRule: customRule)
        let report = VersionCompatibilityChecker().checkCompatibility(config: config, swiftLintVersion: version)
        #expect(report.hasIssues == false)
        for previous in ["0.10.0", version] {
            let plan = MigrationAssistant().detectMigrations(config: config, fromVersion: previous, toVersion: version)
            #expect(plan.steps.allSatisfy { !$0.description.contains(customRule) })
        }
        let health = ConfigurationHealthAnalyzer().analyze(config: config, knownRules: [])
        #expect(health.breakdown.noDeprecatedRules == 100)
    }

    /// SwiftLint 0.65.1 says the key is invalid, custom rule or not, but the list entry is the custom rule.
    @Test("A removed rule's settings go, and the custom rule stays in the list", arguments: [
        ("only_rules", "valid_docs: error"), ("disabled_rules", "valid_docs:\n  severity: error"),
    ])
    func settingsKeyIsStillRemoved(list: String, key: String) throws {
        var config = try Self.config("\(key)\n\(list): [valid_docs]", customRule: "valid_docs")
        let report = VersionCompatibilityChecker().checkCompatibility(config: config, swiftLintVersion: "0.65.1")
        #expect(report.removedRules.map(\.ruleId) == ["valid_docs"])
        let plan = MigrationAssistant().detectMigrations(config: config, fromVersion: "0.10.0", toVersion: "0.65.1")
        #expect(plan.autoApplyableSteps.map(\.id) == ["remove-valid_docs"])

        MigrationAssistant().applyMigration(plan, to: &config)
        #expect((list == "only_rules" ? config.onlyRules : config.disabledRules) == ["valid_docs"])
        #expect(config.customRuleIds == ["valid_docs"])
        #expect(config.builtInRuleIdsAsWritten.isEmpty)
    }

    @Test("Another rule's removal is still planned beside a custom rule")
    func otherRemovedRulesAreStillPlanned() throws {
        let config = try Self.config("disabled_rules: [valid_docs, inert_defer]", customRule: "valid_docs")
        let plan = MigrationAssistant().detectMigrations(config: config, fromVersion: "0.10.0", toVersion: "0.65.1")
        #expect(plan.autoApplyableSteps.map(\.id) == ["remove-inert_defer"])
    }

    @Test("A custom rule a YAML merge key brings in is left alone too", arguments: ["<<: *shared", "<<: [*shared]"])
    func mergedCustomRuleIsNotRetired(merge: String) throws {
        let config = try YAMLConfigurationEngine.parse("""
            shared: &shared {valid_docs: {regex: "TODO"}, own_rule: {regex: "y"}}
            custom_rules:
              \(merge)
              own_rule: {regex: "x"}
            disabled_rules: [valid_docs]

            """)
        #expect(config.customRuleIds == ["valid_docs", "own_rule"])
        let plan = MigrationAssistant().detectMigrations(config: config, fromVersion: "0.10.0", toVersion: "0.65.1")
        #expect(plan.autoApplyableSteps.isEmpty)
    }

    /// SwiftLint reads the alias in a list as `identifier_name`, whatever the custom rule is called.
    @Test("An alias is still renamed beside a custom rule of that name")
    func aliasIsStillRenamed() throws {
        let config = try Self.config("disabled_rules: [variable_name]", customRule: "variable_name")
        let plan = MigrationAssistant().detectMigrations(config: config, fromVersion: "0.65.0", toVersion: "0.65.1")
        #expect(plan.autoApplyableSteps.map(\.id) == ["rename-variable_name-identifier_name"])
    }
}
