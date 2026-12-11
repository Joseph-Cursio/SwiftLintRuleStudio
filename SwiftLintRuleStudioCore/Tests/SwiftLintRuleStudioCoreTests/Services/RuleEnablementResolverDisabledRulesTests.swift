//
//  RuleEnablementResolverDisabledRulesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  disabled_rules turns a rule off whatever its kind: SwiftLint keeps a rule only if
//  disabled_rules doesn't name it, before it asks whether an opt-in or analyzer rule is listed.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct RuleEnablementResolverDisabledRulesTests {

    private func rule(_ ruleId: String, kind: RuleListKind = .standard) -> Rule {
        Rule(
            id: ruleId,
            name: ruleId,
            description: "desc",
            category: .style,
            isOptIn: kind != .standard,
            isAnalyzer: kind == .analyzer
        )
    }

    private func enabled(_ rule: Rule, _ config: YAMLConfigurationEngine.YAMLConfig) -> Bool {
        RuleEnablementResolver.isRuleEnabled(rule, config: config)
    }

    @Test("an opt-in rule under both opt_in_rules and disabled_rules is off")
    func disabledRulesBeatOptInRules() {
        let config = YAMLConfigurationEngine.YAMLConfig.ruleLists(
            optIn: ["empty_count", "first_where"],
            disabled: ["empty_count"]
        )

        #expect(!enabled(rule("empty_count", kind: .optIn), config))
        #expect(enabled(rule("first_where", kind: .optIn), config))
    }

    @Test("an analyzer rule under both analyzer_rules and disabled_rules is off")
    func disabledRulesBeatAnalyzerRules() {
        let config = YAMLConfigurationEngine.YAMLConfig.ruleLists(
            disabled: ["unused_import"],
            analyzer: ["unused_import", "explicit_self"]
        )

        #expect(!enabled(rule("unused_import", kind: .analyzer), config))
        #expect(enabled(rule("explicit_self", kind: .analyzer), config))
    }

    @Test("turning such a rule on takes it out of disabled_rules, so it reads as on")
    func enablingClearsDisabledRules() {
        var config = YAMLConfigurationEngine.YAMLConfig.ruleLists(
            optIn: ["empty_count"],
            disabled: ["empty_count"]
        )

        config.enableRule("empty_count", kind: .optIn)

        #expect(enabled(rule("empty_count", kind: .optIn), config))
        #expect(config.disabledRules?.contains("empty_count") != true)
    }
}
