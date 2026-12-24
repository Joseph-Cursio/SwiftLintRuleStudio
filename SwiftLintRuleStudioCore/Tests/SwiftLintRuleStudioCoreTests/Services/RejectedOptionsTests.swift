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

    private static let lineLength = [
        RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120)),
        RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200)),
        RuleParameter(name: "ignores_urls", type: .boolean, defaultValue: AnyCodable(false)),
    ]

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

    // MARK: - Changes beside an option of the wrong type

    @Test("Rule Detail has the default for an option of another type, and keeps a list or a name as it is")
    func options() throws {
        let config = try parse("""
            line_length:
              warning: '80'
              error: 150
              ignores_urls: 3
              excluded_lines_patterns: [5]
            statement_position:
              statement_mode: abc
            """)
        #expect(Set(config.optionsInEffect(of: "line_length").values.keys) == ["error", "excluded_lines_patterns"])
        #expect(Set(config.optionsInEffect(of: "statement_position").values.keys) == ["statement_mode"])
    }

    @Test("a change to one option leaves out another of the wrong type")
    func changeBesideWrongType() throws {
        var config = try parse("line_length:\n  warning: 90\n  error: '150'\n  ignores_urls: 3\n")
        var settings = try #require(config.settingsInEffect(of: "line_length"))
        settings.parameters?["warning"] = AnyCodable(100)
        try config.changeSettings(of: "line_length", to: settings, parameters: Self.lineLength)
        #expect(try text(config) == "line_length:\n  error: 200\n  warning: 100\n")
        #expect(config.rulesWithInvalidSettings.isEmpty)
    }

    @Test("without a change, an option of the wrong type stays")
    func noChange() throws {
        var config = try parse("line_length:\n  warning: 90\n  ignores_urls: 3\n")
        let before = config
        let settings = RuleConfiguration(parameters: config.optionsInEffect(of: "line_length").values)
        try config.changeSettings(of: "line_length", to: settings, parameters: Self.lineLength)
        #expect(config == before)
    }

    @Test("turning on a switch whose value is quoted writes it")
    func quotedOption() throws {
        var config = try parse("line_length:\n  ignores_urls: 'true'\n")
        var options = config.optionsInEffect(of: "line_length")
        options.values["ignores_urls"] = AnyCodable(true)
        try config.changeSettings(
            of: "line_length",
            to: RuleConfiguration(parameters: options.values),
            parameters: Self.lineLength
        )
        #expect(try text(config) == "line_length:\n  ignores_urls: true\n")
    }

    @Test("a new severity leaves out an option of the wrong type")
    func severity() throws {
        var config = try parse("colon:\n  apply_to_dictionaries: 3\n")
        let rule = Rule(id: "colon", name: "Colon", description: "", category: .style, isOptIn: false)
        #expect(config.setSeverity(.error, of: [rule]).isEmpty)
        #expect(try text(config) == "colon:\n  severity: error\n")
    }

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

    // MARK: - Rules with other blocks than most

    @Test("required_enum_case gets no severity, for which SwiftLint would reject its cases")
    func requiredEnumCase() throws {
        let yaml = "opt_in_rules:\n  - required_enum_case\nrequired_enum_case:\n  Foo:\n    bar: error\n"
        var config = try parse(yaml)
        let before = config
        let rule = Rule(id: "required_enum_case", name: "", description: "", category: .lint, isOptIn: true)
        #expect(config.setSeverity(.warning, of: [rule]).isEmpty)
        #expect(config == before)

        var settings = try #require(config.settingsInEffect(of: rule.id))
        settings.severity = .error
        try config.changeSettings(of: rule.id, to: settings, parameters: nil)
        #expect(config.settings(of: rule.id)?.severity == nil)
        #expect(config.rulesWithInvalidSettings.isEmpty)
    }

    @Test("a new severity leaves out what file_header and deployment_target don't take", arguments: [
        ("file_header", "required_string: 3", "forbidden_string: abc"),
        ("deployment_target", "bogus: 1", "iOS_deployment_target: 15"),
    ])
    func severityOfOtherBlocks(ruleId: String, rejected: String, taken: String) throws {
        var config = try parse("opt_in_rules: [\(ruleId)]\n\(ruleId):\n  \(rejected)\n  \(taken)\n")
        let rule = Rule(id: ruleId, name: "", description: "", category: .lint, isOptIn: true)
        #expect(config.setSeverity(.error, of: [rule]).isEmpty)
        #expect(try text(config).hasSuffix("\(ruleId):\n  \(taken)\n  severity: error\n"))
        #expect(config.rulesWithInvalidSettings.isEmpty)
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

    @Test("a new severity leaves out a name that isn't text")
    func severityBesideName() throws {
        var config = try parse("statement_position:\n  statement_mode: 3\n")
        let rule = Rule(id: "statement_position", name: "", description: "", category: .style, isOptIn: false)
        #expect(config.setSeverity(.error, of: [rule]).isEmpty)
        #expect(try text(config) == "statement_position:\n  severity: error\n")
    }
}
