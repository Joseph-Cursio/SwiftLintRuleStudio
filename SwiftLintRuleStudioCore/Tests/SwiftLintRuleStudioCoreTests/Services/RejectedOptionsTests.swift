//
//  RejectedOptionsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Options SwiftLint rejects, and all the rule's settings with them. `RuleOptionsAgreementTests` has which those are.
//

import Foundation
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

    // MARK: - Rules that read every key

    @Test("a save keeps an `enabled` that makes SwiftLint reject the block, until the rule gets other settings")
    func enabledKey() throws {
        let yaml = "file_header:\n  enabled: true\n  required_string: abc\n"
        var config = try parse(yaml)
        #expect(config.rulesWithInvalidSettings == ["file_header"])
        #expect(try parse(text(config)) == config)
        #expect(try text(config).contains("enabled: true"))

        config.setSettings(
            RuleConfiguration(parameters: ["required_string": AnyCodable("abd")]),
            of: "file_header"
        )
        #expect(try text(config) == "file_header:\n  required_string: abd\n")
        #expect(config.rulesWithInvalidSettings.isEmpty)
    }

    @Test("a block with `enabled` alone doesn't stand for the defaults", arguments: [
        "deployment_target", "file_header", "required_enum_case",
    ])
    func enabledAlone(ruleId: String) throws {
        let config = try parse("\(ruleId):\n  enabled: true\n")
        #expect(!LinkedSettings.takes(RuleConfiguration(), for: ruleId, in: config))
        #expect(try text(config) == "\(ruleId):\n  enabled: true\n")
        #expect(try LinkedSettings.takes(RuleConfiguration(), for: ruleId, in: parse("\(ruleId): {}\n")))
    }

    @Test("an import brings along the `enabled` that the rule had there, and takes away the one here")
    func importedEnabledKey() throws {
        var config = try parse("file_header:\n  enabled: true\n  required_string: abc\n")
        config.takeSettings(from: try parse("file_header:\n  required_string: abc\n"))
        #expect(try text(config) == "file_header:\n  required_string: abc\n")
        config.takeSettings(from: try parse("file_header:\n  enabled: 'true'\n  required_string: abd\n"))
        #expect(try text(config).contains("enabled: 'true'") || text(config).contains("enabled: \"true\""))
    }

    // MARK: - Renames

    @Test("a rename leaves out an option SwiftLint rejects when it adds the old name's options")
    func rename() throws {
        var config = try parse(
            "variable_name:\n  additional_operators: 5\n  allowed_symbols: [_]\nidentifier_name:\n  min_length: 2\n"
        )
        config.renameRule("variable_name", to: "identifier_name")
        #expect(config.rules["identifier_name"]?.parameters?.keys.sorted() == ["allowed_symbols", "min_length"])
    }

    @Test("a rename keeps the old name's options beside a quoted switch, which sets nothing", arguments: [
        "'true'", "'false'",
    ])
    func renameOntoQuotedSwitch(value: String) throws {
        var config = try parse("variable_name:\n  min_length: 2\nidentifier_name: \(value)\n")
        config.renameRule("variable_name", to: "identifier_name")
        #expect(try text(config) == "identifier_name:\n  min_length: 2\n")
    }

    // MARK: - Turning a rule on

    @Test("turning a rule on takes out the `enabled` that makes SwiftLint reject the block")
    func turnOnWithEnabledKey() throws {
        var config = try parse("file_header:\n  enabled: true\n  required_string: abc\n")
        config.turnOnRule("file_header", kind: .optIn)
        #expect(config.rulesWithInvalidSettings.isEmpty)
        #expect(try !text(config).contains("enabled"))
        #expect(try text(config).contains("required_string: abc"))
    }

    @Test("turning a rule on leaves an option SwiftLint rejects, so that the settings before it still count")
    func turnOnWithWrongType() throws {
        var config = try parse("line_length:\n  enabled: false\n  ignores_urls: 3\n")
        config.turnOnRule("line_length", kind: .standard)
        #expect(try text(config) == "line_length:\n  ignores_urls: 3\n")
    }

    // MARK: - What the linked SwiftLint can't show

    @Test("options the SwiftLint linked in the tests lacks", arguments: [
        "no_empty_block: {allow_compact_empty_blocks: 3}",
        "unowned_variable_capture: {allow_explicit_unsafe_unowned: 3}",
    ])
    func newOptions(yaml: String) throws {
        #expect(try parse(yaml + "\n").rulesWithInvalidSettings.count == 1)
        let taken = yaml.replacingOccurrences(of: "3", with: "true")
        #expect(try parse(taken + "\n").rulesWithInvalidSettings.isEmpty)
    }

    @Test("names SwiftLint takes for an option", arguments: [
        "implicit_return: {included: [closure]}",
        "modifier_order: {preferred_modifier_order: [dynamic]}",
        "implicit_optional_initialization: {style: never}",
        "sorted_imports: {grouping: attributes}",
        "todo: {only: [FIXME]}",
    ])
    func takenNames(yaml: String) throws {
        #expect(try parse(yaml + "\n").rulesWithInvalidSettings.isEmpty)
    }
}
