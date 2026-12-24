//
//  RejectedOptionsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Values SwiftLint rejects for a rule.
//

@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct RejectedOptionsTests {
    private func parse(_ yaml: String) throws -> YAMLConfigurationEngine.YAMLConfig {
        try YAMLConfigurationEngine.parse(yaml)
    }

    private func text(_ config: YAMLConfigurationEngine.YAMLConfig) throws -> String {
        try YAMLConfigurationEngine.serialize(config)
    }

    // MARK: - Quoted switches

    @Test("a quoted switch turns no rule on or off, and a save keeps it", arguments: ["'false'", "\"true\""])
    func quotedSwitch(value: String) throws {
        let yaml = "todo: \(value)\n"
        var config = try parse(yaml)
        #expect(config.rules["todo"] == nil)
        #expect(RuleSwitches(config).switchedOff.isEmpty)
        #expect(config.rulesWithInvalidSettings == ["todo"])
        config.disabledRules = ["colon"]
        #expect(try text(config).contains(yaml))
    }

    @Test("a rename keeps the old name's options beside a quoted switch, which sets nothing", arguments: [
        "'true'", "'false'",
    ])
    func renameOntoQuotedSwitch(value: String) throws {
        var config = try parse("variable_name:\n  min_length: 2\nidentifier_name: \(value)\n")
        config.renameRule("variable_name", to: "identifier_name")
        #expect(try text(config) == "identifier_name:\n  min_length: 2\n")
    }
}
