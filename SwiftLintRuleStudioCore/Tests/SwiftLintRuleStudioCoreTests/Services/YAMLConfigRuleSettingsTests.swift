//
//  YAMLConfigRuleSettingsTests.swift
//  SwiftLintRuleStudioCoreTests
//

@testable import SwiftLintRuleStudioCore
import Testing

/// A rule's settings under its current name, a deprecated alias, or as a bare severity or a list of levels.
struct YAMLConfigRuleSettingsTests {
    private typealias Engine = YAMLConfigurationEngine

    /// The file `yaml` becomes when `change` is saved over it.
    private func saved(
        _ yaml: String,
        _ change: (inout YAMLConfigurationEngine.YAMLConfig) throws -> Void
    ) throws -> String {
        var config = try Engine.parse(yaml)
        try change(&config)
        return try Engine.serialize(config, preservingLayoutOf: yaml)
    }

    private static let customRules = "custom_rules:\n  no_print:\n    regex: print\n"

    // MARK: - Reading

    @Test("Settings are read under either name, as a mapping or a bare severity", arguments: [
        "identifier_name:\n  severity: error\n",
        "variable_name:\n  severity: error\n",
        "identifier_name: error\n",
        "variable_name: Error\n",
    ])
    func readsSettings(yaml: String) throws {
        let config = try Engine.parse(yaml)
        #expect(config.settings(of: "identifier_name") == RuleConfiguration(severity: .error))
        #expect(config.settings(of: "line_length") == nil)
    }

    @Test("The current name's settings are read first where the file has both")
    func readsCurrentNameFirst() throws {
        let config = try Engine.parse("variable_name: error\nidentifier_name: warning\n")
        #expect(config.settings(of: "identifier_name")?.severity == .warning)
    }

    @Test("A list of whole numbers is the warning and the error level", arguments: [
        ("[100, 150]", ["warning": 100, "error": 150]),
        ("\n  - 100\n  - 150", ["warning": 100, "error": 150]),
        ("[100]", ["warning": 100]),
        ("[100, 150, 200]", ["warning": 100, "error": 150]),
    ])
    func readsLevels(list: String, levels: [String: Int]) throws {
        let config = try Engine.parse("line_length: \(list)\n")
        let expected = RuleConfiguration(parameters: levels.mapValues { AnyCodable($0) })
        #expect(config.settings(of: "line_length") == expected)
        #expect(config.ruleSettings == ["line_length": expected])
    }

    @Test("A list with anything else in it sets nothing, as SwiftLint has it", arguments: [
        "[]", "['100', '150']", "[100, 150.5]", "[100, a]", "[100, ~]", "[0x64, 150]", "[true]", "[[100, 150]]",
    ])
    func readsNoLevels(list: String) throws {
        let config = try Engine.parse("line_length: \(list)\n")
        #expect(config.settings(of: "line_length") == nil)
        #expect(config.ruleSettings.isEmpty)
    }

    // MARK: - Writing

    @Test("A rule with no settings gets them under its current name")
    func writesNewSettings() throws {
        let result = try saved("reporter: json\n") {
            $0.setSettings(RuleConfiguration(severity: .error), of: "identifier_name")
        }
        #expect(result == "reporter: json\nidentifier_name:\n  severity: error\n")
    }

    @Test("Saving a bare severity unchanged leaves it as it's written", arguments: ["force_cast", "variable_name"])
    func keepsBareSeverity(name: String) throws {
        let yaml = "\(name): error # agreed\n"
        let rule = SwiftLintDeprecations.currentName(of: name)
        let result = try saved(yaml) {
            $0.setSettings(RuleConfiguration(severity: .error), of: rule)
            $0.turnOnRule(rule, kind: .standard)
        }
        #expect(result == yaml)
    }

    @Test("A list of levels stays as it's written unless they change", arguments: [
        "line_length: [100, 150] # agreed\n", "line_length: [100, 150, 200]\n", "line_length:\n  - 100\n  - 150\n",
    ])
    func keepsLevels(yaml: String) throws {
        var levels = ["warning": AnyCodable(100), "error": AnyCodable(150)]
        let kept = try saved(yaml) {
            $0.setSettings(RuleConfiguration(parameters: levels), of: "line_length")
            $0.turnOnRule("line_length", kind: .standard)
        }
        #expect(kept == yaml)

        levels["warning"] = AnyCodable(110)
        let changed = try saved(yaml) { $0.setSettings(RuleConfiguration(parameters: levels), of: "line_length") }
        #expect(try Engine.parse(changed).settings(of: "line_length")?.parameters == levels)
    }

    @Test("A shorthand leaves the file with the rule's last setting, and one that can't be read stays", arguments: [
        ("line_length: [100, 150]\n", ""),
        ("line_length: error\n", ""),
        ("line_length: 100\n", ""),
        ("line_length: [a]\n", "line_length: [a]\n"),
    ])
    func removesShorthand(settings: String, left: String) throws {
        let result = try saved("reporter: json\n" + settings) {
            $0.setSettings(RuleConfiguration(enabled: true), of: "line_length")
        }
        #expect(result == "reporter: json\n" + left)
    }

    // MARK: - Turning on and off

    @Test("A rule that is turned on keeps its settings under the alias the file has")
    func turnsOnKeepingAlias() throws {
        let result = try saved("disabled_rules:\n  - variable_name\nvariable_name:\n  min_length: 2\n") {
            $0.turnOnRule("identifier_name", kind: .standard)
        }
        #expect(result == "variable_name:\n  min_length: 2\n")
    }

    @Test("A rule that is turned off loses its settings, whatever their name and form", arguments: [
        "line_length:\n  warning: 140\n",
        "line_length: 140\n",
        "line_length:\n  - 140\n  - 200\n",
        "line_length: error\n",
    ])
    func turnsOffDroppingSettings(settings: String) throws {
        let result = try saved("reporter: json\n" + settings) {
            try $0.turnOffRules(["line_length"]) { _ in .standard }
        }
        #expect(result == "reporter: json\ndisabled_rules:\n  - line_length\n")
    }

    @Test("Turning a rule off clears its settings under both names")
    func turnsOffDroppingBothNames() throws {
        let result = try saved("reporter: json\nvariable_name: error\nidentifier_name:\n  min_length: 2\n") {
            try $0.turnOffRules(["identifier_name"]) { _ in .standard }
        }
        #expect(result == "reporter: json\ndisabled_rules:\n  - identifier_name\n")
    }

    @Test("A refused change leaves the settings alone")
    func refusalKeepsSettings() throws {
        var config = try Engine.parse("only_rules:\n  - force_cast\nforce_cast: error\n")
        let start = config
        #expect(throws: YAMLConfigError.self) {
            try config.turnOffRules(["force_cast"]) { _ in .standard }
        }
        #expect(config == start)
    }

    // MARK: - custom_rules

    @Test("custom_rules, a rule in the catalog, never loses the user's rules")
    func customRulesStay() throws {
        let turnedOff = try saved(Self.customRules) { try $0.turnOffRules(["custom_rules"]) { _ in .standard } }
        #expect(turnedOff == Self.customRules + "disabled_rules:\n  - custom_rules\n")

        let turnedOn = try saved("disabled_rules:\n  - custom_rules\n" + Self.customRules) {
            $0.turnOnRule("custom_rules", kind: .standard)
        }
        #expect(turnedOn == Self.customRules)

        let severity = try saved(Self.customRules) {
            $0.setSettings(RuleConfiguration(severity: .error), of: "custom_rules")
        }
        #expect(severity == Self.customRules)
    }

    // MARK: - Simulation

    @Test("Simulating a rule with new options edits the settings the file has")
    func simulationEditsAlias() throws {
        let result = try saved("variable_name:\n  min_length: 2\n") {
            ConfigRuleEnabler.enableRule(
                "identifier_name",
                in: &$0,
                isOptIn: false,
                isAnalyzer: false,
                parameterOverrides: ["min_length": AnyCodable(4)]
            )
        }
        #expect(result == "variable_name:\n  min_length: 4\n")
    }

    @Test("Simulating a rule with new options takes the file's others out, as a save would")
    func simulationReplacesOptions() throws {
        func simulated(_ options: [String: AnyCodable]?) throws -> String {
            try saved("line_length:\n  warning: 150\n  error: 200\n") {
                ConfigRuleEnabler.enableRule(
                    "line_length", in: &$0, isOptIn: false, isAnalyzer: false, parameterOverrides: options
                )
            }
        }
        #expect(try simulated(["warning": AnyCodable(150)]) == "line_length:\n  warning: 150\n")
        #expect(try !simulated([:]).contains("line_length"))
        #expect(try simulated(nil) == "line_length:\n  warning: 150\n  error: 200\n")
    }
}
