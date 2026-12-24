//
//  RejectedRuleSettingsAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  Which values Core takes for a rule's settings, checked against the linked SwiftLint (issue #319)
//

import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("The values that count as a rule's settings are the ones the linked SwiftLint takes")
struct RejectedRuleSettingsAgreementTests {
    /// SwiftLint 0.65.1 as released reads this one's options otherwise than the commit linked here, from before that.
    private static let changedSince: Set = ["unowned_variable_capture"]
    /// They check more in a block than its severity and levels.
    private static let checkingBlocks: Set = ["deployment_target", "file_header", "missing_docs", "required_enum_case"]

    @Test("Every rule, with every form a value can have", arguments: [
        "error", "Error", "abc", "130", "3.5", "true", "", "[120]", "[120, 200]", "[1, 2, 3]", "[a]",
        "{severity: error}", "{severity: Error}", "{severity: abc}", "{severity: 3}", "{severity: }",
        "{severity: error, bogus: 1}", "{severity: 3, bogus: 1}", "{bogus: 1}", "{}",
        "{warning: 5}", "{warning: 5, error: 6}", "{error: 6}", "{warning: a}", "{warning: 5, error: '6'}",
        "{warning: 5, error: }", "{warning: 5.5}", "{severity: error, warning: a}",
    ])
    func everyRule(value: String) throws {
        let rules = Set(SwiftLintConfigurationProbe.registeredRules.map(\.id))
            .subtracting(Self.changedSince + ["custom_rules"])
        let parsed = try #require(try YAMLConfigurationEngine.nodeToAny(
            #require(try ConfigurationYAML.compose("rule: \(value)")?.mapping?["rule"])
        ))
        let read = SwiftLintConfigurationProbe.rulesReading(parsed).intersection(rules)

        let config = try YAMLConfigurationEngine.parse(rules.map { "\($0): \(value)\n" }.joined())
        let taken = LinkedSettings.emptyRules(in: config.passthroughNodes)
            .union(config.ruleSettings.filter { LinkedSettings.takes($0.value, for: $0.key, in: config) }.keys)
        let checked = value.hasPrefix("{") ? rules.subtracting(Self.checkingBlocks) : rules
        #expect(taken.intersection(checked) == read.intersection(checked))
    }
}
