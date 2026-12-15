//
//  HealthScoreDeprecatedRulesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The health score's "No Deprecated Rules" component, read from `SwiftLintDeprecations`.
//  It scored 100 for every configuration while it used an empty set of examples (#119).
//

import PropertyBased
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("Health score: deprecated rules")
struct HealthScoreDeprecatedRulesTests {

    /// Every name SwiftLint has renamed, deprecated or removed.
    private static let deprecatedIds = Set(SwiftLintDeprecations.deprecatedRules.keys)
        .union(SwiftLintDeprecations.removedRules.keys)
        .sorted()

    private static func rule(_ ruleId: String) -> Rule {
        Rule(id: ruleId, name: ruleId, description: "", category: .lint, isOptIn: false)
    }

    private static func report(_ yaml: String, knownRules: [Rule] = []) throws -> ConfigHealthReport {
        ConfigurationHealthAnalyzer().analyze(
            config: try YAMLConfigurationEngine.parse(yaml),
            knownRules: knownRules
        )
    }

    private static func score(_ yaml: String, knownRules: [Rule] = []) throws -> Int {
        try report(yaml, knownRules: knownRules).breakdown.noDeprecatedRules
    }

    @Test("A config that names only current rules scores 100")
    func currentRulesScoreFull() throws {
        #expect(try Self.score("disabled_rules: [todo]\n") == 100)
        #expect(try Self.score("opt_in_rules: [empty_count]\nidentifier_name:\n  min_length: 2\n") == 100)
    }

    @Test(
        "A deprecated name costs 25 wherever the config has it",
        arguments: [
            "disabled_rules: [variable_name]\n",
            "opt_in_rules: [variable_name]\n",
            "only_rules: [variable_name]\n",
            "analyzer_rules: [variable_name]\n",
            "variable_name:\n  min_length: 2\n",
            "variable_name: error\n",
        ]
    )
    func deprecatedNameIsFoundEverywhere(_ yaml: String) throws {
        #expect(try Self.score(yaml) == 75)
    }

    @Test("Each deprecated rule counts once, and the score stops at 0")
    func eachRuleCountsOnce() throws {
        #expect(try Self.score("disabled_rules: [variable_name]\nvariable_name:\n  min_length: 2\n") == 75)
        #expect(try Self.score("disabled_rules: [variable_name, operator_whitespace]\n") == 50)
        let four = "variable_name, operator_whitespace, if_let_shadowing, redundant_self_in_closure"
        #expect(try Self.score("disabled_rules: [\(four)]\n") == 0)
        #expect(try Self.score("disabled_rules: [\(four), inert_defer]\n") == 0)
    }

    @Test("Deprecated rules with no replacement and removed rules count too")
    func retiredRulesCount() throws {
        #expect(try Self.score("disabled_rules: [inert_defer]\n") == 75)
        #expect(try Self.score("disabled_rules: [valid_docs]\n") == 75)
    }

    @Test("An old name the installed SwiftLint still has as a rule isn't deprecated there")
    func oldNameStillCurrentInOlderSwiftLint() throws {
        let renamed = "disabled_rules: [redundant_self_in_closure]\n"
        #expect(try Self.score(renamed, knownRules: [Self.rule("redundant_self_in_closure")]) == 100)
        #expect(try Self.score(renamed, knownRules: [Self.rule("redundant_self")]) == 75)

        let removed = "disabled_rules: [opaque_over_existential]\n"
        #expect(try Self.score(removed, knownRules: [Self.rule("opaque_over_existential")]) == 100)

        // Deprecated with no new name: SwiftLint kept it as a rule, with a warning, before removing it.
        #expect(try Self.score("disabled_rules: [inert_defer]\n", knownRules: [Self.rule("inert_defer")]) == 75)
    }

    @Test("The component reaches the total with its weight of 10")
    func componentReachesTotal() throws {
        let clean = try Self.report("disabled_rules: [a, b, c, d]\n")
        let deprecated = try Self.report(
            "disabled_rules: [variable_name, operator_whitespace, if_let_shadowing, inert_defer]\n"
        )
        #expect(clean.score - deprecated.score == 10)
    }

    @Test("The score is 100 less 25 for each deprecated rule named, whatever else the config names")
    func scoreCountsDeprecatedRules() async {
        let ids = Self.deprecatedIds
        await propertyCheck(
            input: Gen<Int>.int(in: 0 ... (ids.count - 1)).array(of: 0...6),
            Gen<Int>.int(in: 0...3)
        ) { indices, split in
            let named = indices.map { ids[$0] }
            var config = YAMLConfigurationEngine.YAMLConfig()
            config.disabledRules = named.prefix(split) + ["todo"]
            config.optInRules = named.dropFirst(split) + ["empty_count"]

            let report = ConfigurationHealthAnalyzer().analyze(config: config, knownRules: [])
            #expect(report.breakdown.noDeprecatedRules == max(0, 100 - 25 * Set(named).count))
        }
    }
}
