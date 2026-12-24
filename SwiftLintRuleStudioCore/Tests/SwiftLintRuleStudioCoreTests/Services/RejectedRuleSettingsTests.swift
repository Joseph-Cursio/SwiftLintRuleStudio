//
//  RejectedRuleSettingsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Values SwiftLint rejects for a rule. `RejectedRuleSettingsAgreementTests` has which those are.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
final class RejectedRuleSettingsTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RejectedRuleSettings-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ text: String, to name: String = ".swiftlint.yml") throws {
        try text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private func load() throws -> YAMLConfigurationEngine.YAMLConfig {
        try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: folder.appendingPathComponent(".swiftlint.yml"))
    }

    /// What a save writes for `config`, and what a load has then.
    private func saved(_ config: YAMLConfigurationEngine.YAMLConfig) throws -> YAMLConfigurationEngine.YAMLConfig {
        let file = folder.appendingPathComponent(".swiftlint.yml")
        let text = try String(contentsOf: file, encoding: .utf8)
        try write(YAMLConfigurationEngine.serialize(config, preservingLayoutOf: text))
        return try load()
    }

    @Test("the file's rejected value leaves the parent's settings, until a change replaces it", arguments: [
        ("todo", "todo:\n  severity: 3\n"), ("todo", "todo:\n  severity: 3\n  only: [TODO]\n"),
        ("force_try", "force_try: 130\n"),
    ])
    func rejectedInFile(ruleId: String, entry: String) throws {
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try write("\(ruleId):\n  severity: error\n", to: "team.yml")
        try write("parent_config: team.yml\n" + entry)
        var config = try load()
        #expect(config.settingsInEffect(of: ruleId)?.severity == .error)
        #expect(config.linkedSource(ofSettingsOf: ruleId) == .parentConfig("team.yml"))

        // A save of something else leaves it as it is.
        config.disabledRules = ["colon"]
        config = try saved(config)
        #expect(try String(contentsOf: file, encoding: .utf8).contains(entry))
        #expect(config.settingsInEffect(of: ruleId)?.severity == .error)

        try config.changeSettings(of: ruleId, to: RuleConfiguration(severity: .warning), parameters: nil)
        for changed in [config, try saved(config)] {
            #expect(changed.settingsInEffect(of: ruleId)?.severity == .warning)
            #expect(changed.linkedSource(ofSettingsOf: ruleId) == nil)
        }
    }

    @Test("a change to what the file has in a form SwiftLint rejects is written")
    func changeToRejectedValue() throws {
        try write("line_length: 90\nfunction_body_length:\n  severity: warning\n", to: "team.yml")
        try write("parent_config: team.yml\nline_length:\n  warning: \"80\"\nfunction_body_length: error\n")
        var config = try load()
        try config.changeSettings(
            of: "line_length",
            to: RuleConfiguration(parameters: ["warning": AnyCodable(80)]),
            parameters: nil
        )
        try config.changeSettings(of: "function_body_length", to: RuleConfiguration(severity: .error), parameters: nil)
        config = try saved(config)
        #expect(config.settingsInEffect(of: "line_length")?.parameters?["warning"]?.value as? Int == 80)
        #expect(config.settingsInEffect(of: "function_body_length")?.severity == .error)
        #expect(config.linkedSource(ofSettingsOf: "line_length") == nil)
        #expect(config.linkedSource(ofSettingsOf: "function_body_length") == nil)
    }

    @Test("a severity that isn't one leaves the settings before it, for a rule with keys of its own", arguments: [
        "deployment_target", "file_header", "required_enum_case",
    ])
    func rulesCheckingBlocks(ruleId: String) throws {
        let config = try YAMLConfigurationEngine.parse("\(ruleId):\n  severity: 3\n")
        let settings = try #require(config.settings(of: ruleId))
        #expect(!LinkedSettings.takes(settings, for: ruleId, in: config))
    }

    @Test("a block with a merge key counts, as that can bring in a severity")
    func mergeKey() throws {
        try write("force_cast: warning\n", to: "team.yml")
        try write("parent_config: team.yml\nbase: &base\n  severity: error\nforce_cast:\n  <<: *base\n")
        #expect(try load().linkedSource(ofSettingsOf: "force_cast") == nil)
    }

    @Test("a rename leaves out a severity that isn't one when it adds the old name's options")
    func renameIntoRejectedBlock() throws {
        var config = try YAMLConfigurationEngine.parse(
            "redundant_self_in_closure:\n  only_in_closures: false\nredundant_self:\n  severity: 3\n"
        )
        config.renameRule("redundant_self_in_closure", to: "redundant_self")
        #expect(try YAMLConfigurationEngine.serialize(config) == "redundant_self:\n  only_in_closures: false\n")
    }

    @Test("a simulation has the change to what the file has in a form SwiftLint rejects")
    func simulation() throws {
        var config = try YAMLConfigurationEngine.parse("line_length:\n  warning: \"80\"\n")
        ConfigRuleEnabler.enableRule(
            "line_length",
            in: &config,
            isOptIn: false,
            isAnalyzer: false,
            parameterOverrides: ["warning": AnyCodable(80)]
        )
        #expect(config.settings(of: "line_length")?.parameters?["warning"]?.value is Int)
    }

    @Test("a child_config that names the rule with nothing after it hides the file's rejected settings")
    func emptyInChild() throws {
        try write("todo:\n", to: "team.yml")
        try write("child_config: team.yml\ntodo:\n  severity: 3\n  only: [TODO]\n")
        let config = try load()
        #expect(config.linkedSettings.around(config).rules["todo"]?.parameters == nil)
        #expect(config.settingsInEffect(of: "todo")?.parameters == nil)
    }

    @Test("the same rejected values don't differ when one file pulls in another")
    func comparison() throws {
        let rejected = "force_cast: 130\nforce_try:\n  severity: 3\nfunction_body_length: error\n"
        try write("excluded: [Pods]\n", to: "team.yml")
        try write("parent_config: team.yml\n" + rejected)
        try write(rejected, to: "other.yml")
        let result = try ConfigComparisonService().compare(
            ComparedConfig(file: folder.appendingPathComponent(".swiftlint.yml"), label: "A"),
            with: ComparedConfig(file: folder.appendingPathComponent("other.yml"), label: "B"),
            knownRules: []
        )
        #expect(result.inBothDifferent.isEmpty)
        #expect(result.onlyInFirst.isEmpty)
        #expect(result.onlyInSecond.isEmpty)
    }

    @Test("a rejected value counts under an old name, and after a rename")
    func aliases() throws {
        try write("opening_brace: error\nforce_cast: error\n", to: "team.yml")
        try write("parent_config: team.yml\nopening_brace_old:\n  severity: 3\n")
        var config = try load()
        config.renameRule("opening_brace_old", to: "opening_brace")
        #expect(config.settingsInEffect(of: "opening_brace")?.severity == .error)
        #expect(try saved(config).settingsInEffect(of: "opening_brace")?.severity == .error)

        try write("identifier_name:\n  min_length: 5\n", to: "team.yml")
        try write("parent_config: team.yml\nvariable_name: 130\n")
        #expect(try load().settingsInEffect(of: "identifier_name")?.parameters?["min_length"]?.value as? Int == 5)
    }

    @Test("settings for a rule SwiftLint doesn't list count, whatever they are")
    func unknownRule() throws {
        try write("some_new_rule: error\n", to: "team.yml")
        try write("parent_config: team.yml\nsome_new_rule: 130\n")
        #expect(try load().linkedSource(ofSettingsOf: "some_new_rule") == nil)
    }

    @Test("the Config Map shows a rejected value only without another, and never as what a later file overrides")
    func configMap() throws {
        try write("force_cast: 130\nforce_try: 130\n", to: "team.yml")
        try write("parent_config: team.yml\nforce_cast: error\n")
        let tree = ConfigTreeDiscovery().discover(in: folder)
        let resolved = ResolvedConfigurationEngine().resolve(at: folder, in: tree)
        let rows = ConfigMapPresenter().display(for: resolved, in: tree).ruleRows
        #expect(rows.map(\.id) == ["force_cast", "force_try"])
        #expect(rows.map(\.state) == ["error", "configured"])
        #expect(rows.map(\.setBy) == ["root", "team.yml"])
        #expect(rows.map(\.detail) == [nil, nil])
    }

    @Test("a folder's settings override the root's, which came after a rejected value")
    func configMapFolder() throws {
        try write("force_cast: 130\n", to: "team.yml")
        try write("parent_config: team.yml\nforce_cast: error\n")
        let nested = folder.appendingPathComponent("Tests", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try write("force_cast: warning\n", to: "Tests/.swiftlint.yml")
        let tree = ConfigTreeDiscovery().discover(in: folder)
        let resolved = ResolvedConfigurationEngine().resolve(at: nested, in: tree)
        let row = try #require(ConfigMapPresenter().display(for: resolved, in: tree).ruleRows.first)
        #expect(row.state == "warning")
        #expect(row.detail == "overrides root")
    }
}
