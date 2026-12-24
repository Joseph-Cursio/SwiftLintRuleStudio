//
//  RuleSettingsNameTests.swift
//  SwiftLintRuleStudioTests
//
//  Rule Detail and the Rule Browser over settings the file has under a rule's deprecated name,
//  or as a bare severity (`force_cast: error`) or a list of levels (`line_length: [100, 150]`).
//  Both used to look only for a mapping under the current name: Rule Detail showed the defaults
//  and saved them as a second block, which SwiftLint rejects along with the rest of the file, and
//  turning the rule off left its settings behind.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct RuleSettingsNameTests {
    private static let binding = RuleDetailViewModelTestHelpers.createTestRule(
        id: "shorthand_optional_binding", isOptIn: true
    )
    private static let forceCast = RuleDetailViewModelTestHelpers.createTestRule(id: "force_cast", isOptIn: false)
    private static let identifierName = RuleDetailViewModelTestHelpers.createTestRule(
        id: "identifier_name", isOptIn: false
    )

    // MARK: - Rule Detail

    /// The file after `change` is made in Rule Detail and saved.
    private func detail(
        _ rule: Rule,
        over content: String,
        change: (RuleDetailViewModel) -> Void
    ) throws -> String {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: content)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let viewModel = RuleDetailViewModel(rule: rule, yamlEngine: YAMLConfigurationEngine(configPath: configPath))
        try viewModel.loadConfiguration()
        change(viewModel)
        try viewModel.saveConfiguration()
        return try String(contentsOf: configPath, encoding: .utf8)
    }

    @Test("Turning a rule on in Rule Detail keeps its settings under the name the file has", arguments: [
        "if_let_shadowing:\n  severity: error\n",
        "if_let_shadowing: error\n",
        "shorthand_optional_binding: error\n",
    ])
    func detailTurnsOnKeepingSettings(settings: String) throws {
        let saved = try detail(Self.binding, over: settings + "opt_in_rules:\n  - empty_count\n") {
            $0.updateEnabled(true)
        }

        #expect(saved == settings + "opt_in_rules:\n  - empty_count\n  - shorthand_optional_binding\n")
    }

    @Test("Rule Detail shows a severity the file has under the old name or as a bare value", arguments: [
        "variable_name:\n  severity: error\n",
        "variable_name: error\n",
        "identifier_name: error\n",
    ])
    func detailShowsSeverity(content: String) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: content)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let viewModel = RuleDetailViewModel(
            rule: Self.identifierName,
            yamlEngine: YAMLConfigurationEngine(configPath: configPath)
        )

        try viewModel.loadConfiguration()

        #expect(viewModel.severity == .error)
        #expect(viewModel.pendingChanges == nil)
    }

    @Test("Rule Detail edits options under the rule's old name in place")
    func detailEditsOptionsInPlace() throws {
        let saved = try detail(Self.identifierName, over: "variable_name:\n  min_length: 2\n  max_length: 50\n") {
            #expect($0.parameterValues["min_length"]?.value as? Int == 2)
            $0.updateParameter("min_length", value: AnyCodable(3))
        }

        #expect(saved == "variable_name:\n  min_length: 3\n  max_length: 50\n")
    }

    @Test("Rule Detail shows the levels the file has as a list, and an edit keeps the others")
    func detailKeepsLevels() throws {
        let rule = RuleDetailViewModelTestHelpers.createTestRule(id: "line_length", isOptIn: false)
        let saved = try detail(rule, over: "line_length: [100, 150]\n") {
            #expect($0.parameterValues == ["warning": AnyCodable(100), "error": AnyCodable(150)])
            #expect($0.severity == nil)
            #expect($0.pendingChanges == nil)
            $0.updateParameter("warning", value: AnyCodable(110))
        }

        #expect(saved == "line_length:\n  error: 150\n  warning: 110\n")
    }

    /// Both have a level that is the default, which a save leaves out when an option is edited.
    @Test("Turning a rule on leaves the settings that weren't edited as they're written", arguments: [
        "line_length: [120, 200] # agreed\n",
        "line_length: # agreed\n  error: 150\n  warning: 120\n",
    ])
    func detailLeavesSettingsAlone(settings: String) throws {
        let rule = Rule(
            id: "line_length",
            name: "Line Length",
            description: "",
            category: .metrics,
            isOptIn: false,
            parameters: [
                RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120)),
                RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200)),
            ]
        )
        let off = "reporter: json\ndisabled_rules:\n  - line_length\n"
        let saved = try detail(rule, over: off + settings) { $0.updateEnabled(true) }

        #expect(saved == "reporter: json\n" + settings)
    }

    @Test("A new severity replaces the one the file has, under its name", arguments: [
        ("if_let_shadowing: error\n", "if_let_shadowing:\n  severity: warning\n"),
        ("shorthand_optional_binding: error\n", "shorthand_optional_binding:\n  severity: warning\n"),
    ])
    func detailChangesSeverityInPlace(settings: String, expected: String) throws {
        let lists = "opt_in_rules:\n  - shorthand_optional_binding\n"
        let saved = try detail(Self.binding, over: lists + settings) { $0.updateSeverity(.warning) }

        #expect(saved == lists + expected)
    }

    // MARK: - Turning off

    nonisolated private static let settingsThatGo = [
        "identifier_name:\n  min_length: 2\n",
        "variable_name:\n  min_length: 2\n",
        "identifier_name: error\n",
        "variable_name: error\n",
    ]

    @Test("Rule Detail takes a rule's settings out when it turns the rule off", arguments: settingsThatGo)
    func detailTurnsOffDroppingSettings(settings: String) throws {
        let saved = try detail(Self.identifierName, over: "reporter: json\n" + settings) { $0.updateEnabled(false) }

        #expect(saved == "reporter: json\ndisabled_rules:\n  - identifier_name\n")
    }

    @Test("The Rule Browser takes a rule's settings out when it turns the rule off", arguments: settingsThatGo)
    func browserTurnsOffDroppingSettings(settings: String) throws {
        let saved = try browse(Self.identifierName, over: "reporter: json\n" + settings) {
            $0.disableSelectedRules(yamlEngine: $1)
        }

        #expect(saved == "reporter: json\ndisabled_rules:\n  - identifier_name\n")
    }

    // MARK: - Rule Browser

    /// The file after `change` is made to `rule` in the Rule Browser and saved.
    private func browse(
        _ rule: Rule,
        over content: String,
        change: (RuleBrowserViewModel, YAMLConfigurationEngine) -> Void
    ) throws -> String {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: content)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let cacheManager = CacheManager()
        let registry = RuleRegistry(
            swiftLintCLI: SwiftLintCLIActor(cacheManager: cacheManager),
            cacheManager: cacheManager
        )
        registry.setRulesForTesting([rule])
        let viewModel = RuleBrowserViewModel(ruleRegistry: registry)
        let yamlEngine = YAMLConfigurationEngine(configPath: configPath)
        viewModel.selectedRuleIds = [rule.id]
        change(viewModel, yamlEngine)
        try viewModel.saveBulkChanges()
        return try String(contentsOf: configPath, encoding: .utf8)
    }

    @Test("Setting a severity in the Rule Browser changes the settings the file has", arguments: [
        ("variable_name:\n  min_length: 2\n", "variable_name:\n  min_length: 2\n  severity: warning\n"),
        ("variable_name: error\n", "variable_name:\n  severity: warning\n"),
        ("identifier_name: error\n", "identifier_name:\n  severity: warning\n"),
    ])
    func browserSetsSeverityInPlace(settings: String, expected: String) throws {
        let saved = try browse(Self.identifierName, over: settings) {
            $0.setSeverityForSelected(.warning, yamlEngine: $1)
        }

        #expect(saved == expected)
    }

    @Test("Setting the severity a rule already has changes nothing")
    func browserKeepsBareSeverity() throws {
        let saved = try browse(Self.forceCast, over: "force_cast: error\n") {
            $0.setSeverityForSelected(.error, yamlEngine: $1)
        }

        #expect(saved == "force_cast: error\n")
    }

    @Test("Setting a severity for custom_rules leaves the user's rules alone")
    func browserKeepsCustomRules() throws {
        let content = "custom_rules:\n  no_print:\n    regex: print\n"
        let customRules = RuleDetailViewModelTestHelpers.createTestRule(id: "custom_rules", isOptIn: false)
        let saved = try browse(customRules, over: content) {
            $0.setSeverityForSelected(.error, yamlEngine: $1)
        }

        #expect(saved == content)
    }
}
