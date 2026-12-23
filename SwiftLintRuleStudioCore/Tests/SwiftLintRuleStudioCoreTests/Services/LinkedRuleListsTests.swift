//
//  LinkedRuleListsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What the app knows, and says, of rules that a `parent_config` or `child_config` turns on or off
//  (issue #215). That it agrees with SwiftLint is checked in the backend package, in
//  LinkedRuleListsAgreementTests.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct LinkedRuleListsTests {
    private static let identifierName = Rule(
        id: "identifier_name", name: "Identifier Name", description: "", category: .style, isOptIn: false
    )
    private static let emptyCount = Rule(
        id: "empty_count", name: "Empty Count", description: "", category: .performance, isOptIn: true
    )

    /// An engine for the `.swiftlint.yml` of a workspace holding `files`, keyed by their path in it, once it has
    /// read it.
    private static func loadedEngine(_ files: [String: String]) throws -> YAMLConfigurationEngine {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedRuleListsTests-\(UUID().uuidString)", isDirectory: true)
        let workspace = base.appendingPathComponent("Workspace", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        for (path, text) in files {
            let file = workspace.appendingPathComponent(path).standardizedFileURL
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        let engine = YAMLConfigurationEngine(configPath: workspace.appendingPathComponent(".swiftlint.yml"))
        try engine.load()
        return engine
    }

    private static func isOn(_ rule: Rule, _ files: [String: String]) throws -> Bool {
        try RuleEnablementResolver.isRuleEnabled(rule, config: loadedEngine(files).getConfig())
    }

    @Test("Configs that SwiftLint drops for how they name each other, or for one of them, say nothing", arguments: [
        "parent_config: ../Workspace/.swiftlint.yml\n",
        "child_config: other.yml\n",
        "identifier_name: warning\nvariable_name: error\n",
    ])
    func refusedConfigs(line: String) throws {
        func isOn(with line: String) throws -> Bool {
            try Self.isOn(Self.emptyCount, [
                "../Shared/team.yml": line + "opt_in_rules: [empty_count]\n",
                ".swiftlint.yml": "parent_config: ../Shared/team.yml\n",
            ])
        }
        #expect(try isOn(with: "child_config:\nparent_config: 1\n"), "SwiftLint ignores both")
        #expect(try !isOn(with: line))
    }

    @Test("A parent's own parent counts, and the nearer one wins")
    func grandparent() throws {
        let own = "parent_config: ../Shared/team.yml\n"
        #expect(try !Self.isOn(Self.identifierName, [
            "../Shared/base.yml": "disabled_rules: [variable_name]\n",
            "../Shared/team.yml": "parent_config: base.yml\n",
            ".swiftlint.yml": own,
        ]))
        #expect(try Self.isOn(Self.identifierName, [
            "../Shared/base.yml": "disabled_rules: [variable_name]\n",
            "../Shared/team.yml": "parent_config: base.yml\nopt_in_rules: [identifier_name]\n",
            ".swiftlint.yml": own,
        ]))
    }

    /// SwiftLint 0.65.1 drops the whole root configuration when it can't use one of its files.
    @Test("Linked configs count for nothing when SwiftLint can't use one of them", arguments: [
        "disabled_rules: [identifier_name\n",
        "only_rules: [force_cast]\ndisabled_rules: [identifier_name]\n",
    ])
    func unusableParent(parent: String) throws {
        #expect(try Self.isOn(Self.identifierName, [
            "team.yml": parent, ".swiftlint.yml": "parent_config: team.yml\n",
        ]))
    }

    /// Found by comparing random configs with SwiftLint 0.65.1.
    @Test("Beneath a parent's only_rules, a rule listed in both disabled_rules and analyzer_rules is off")
    func disabledAnalyzerRule() throws {
        let unusedImport = Rule(
            id: "unused_import", name: "Unused Import", description: "", category: .lint,
            isOptIn: true, isAnalyzer: true
        )
        #expect(try !Self.isOn(unusedImport, [
            "team.yml": "only_rules: [force_cast]\nanalyzer_rules: [unused_import]\n",
            ".swiftlint.yml": "parent_config: team.yml\ndisabled_rules: [unused_import]\n"
                + "analyzer_rules: [unused_import]\n",
        ]))
    }

    @Test("The preview says the rule turns on, and knows it still with the rule catalog")
    func preview() throws {
        let engine = try Self.loadedEngine([
            "team.yml": "disabled_rules: [identifier_name]\n", ".swiftlint.yml": "parent_config: team.yml\n",
        ])
        var config = engine.getConfig()
        config.turnOnRule("identifier_name", kind: .standard)

        let diff = engine.generateDiff(proposedConfig: config)
        #expect(diff.changes == ConfigChangeSummary(turnedOn: ["identifier_name"]))
        let knowing = diff.knowing([Self.identifierName, Self.emptyCount])
        #expect(knowing.changes == ConfigChangeSummary(turnedOn: ["identifier_name"]))
        #expect(knowing.knowing([Self.identifierName]).changes == knowing.changes)
    }

    @Test("The preview says an opt-in rule its parent turns on turns off")
    func previewOfTurningOff() throws {
        let engine = try Self.loadedEngine([
            "team.yml": "opt_in_rules: [empty_count]\n", ".swiftlint.yml": "parent_config: team.yml\n",
        ])
        var config = engine.getConfig()
        try config.turnOffRules(["empty_count"]) { _ in .optIn }

        let diff = engine.generateDiff(proposedConfig: config).knowing([Self.emptyCount])
        #expect(diff.changes == ConfigChangeSummary(turnedOff: ["empty_count"]))
    }

    @Test("The refusal names the child config that decides, and only the rules it decides")
    func refusal() throws {
        let engine = try Self.loadedEngine([
            "Config/strict.yml": "disabled_rules: [identifier_name]\n",
            ".swiftlint.yml": "child_config: Config/strict.yml\n",
        ])
        let config = engine.getConfig()
        let rules = [Self.identifierName, Self.emptyCount]

        #expect(config.overruledByLinkedConfigs(rules, enabled: true).map(\.id) == ["identifier_name"])
        let error = #expect(throws: YAMLConfigError.self) {
            try config.checkLinkedConfigs(allow: rules, enabled: true)
        }
        #expect(error?.localizedDescription == "Config/strict.yml decides whether identifier_name runs. "
            + "The configuration pulls it in with child_config, so SwiftLint reads it last, and "
            + "a change here can't turn the rule on. Change Config/strict.yml instead.")
        #expect(throws: Never.self) {
            try config.checkLinkedConfigs(allow: [Self.emptyCount], enabled: true)
        }
    }

    @Test("The refusal names every child config that decides, each with its rules")
    func refusalByTwo() throws {
        let engine = try Self.loadedEngine([
            "strict.yml": "child_config: stricter.yml\ndisabled_rules: [identifier_name, todo]\n",
            "stricter.yml": "disabled_rules: [empty_count]\nopt_in_rules: [todo]\n",
            ".swiftlint.yml": "child_config: strict.yml\n",
        ])
        let config = engine.getConfig()
        let todo = Rule(id: "todo", name: "Todo", description: "", category: .lint, isOptIn: false)

        let error = #expect(throws: YAMLConfigError.self) {
            try config.checkLinkedConfigs(allow: [Self.identifierName, Self.emptyCount, todo], enabled: true)
        }
        #expect(error?.localizedDescription == "strict.yml decides whether identifier_name runs. "
            + "stricter.yml decides whether empty_count runs. "
            + "The configuration pulls them in with child_config, so SwiftLint reads them last, and "
            + "a change here can't turn the rules on. Change strict.yml and stricter.yml instead.")
    }

    @Test("A rule that `all` has on already isn't said to turn on when the file lists it", arguments: [
        "only_rules: [line_length]\n", "disabled_rules: [empty_count]\n",
    ])
    func everyOptInRule(parent: String) throws {
        let files = ["team.yml": parent, ".swiftlint.yml": "parent_config: team.yml\nopt_in_rules: [all]\n"]
        let engine = try Self.loadedEngine(files)
        #expect(try Self.isOn(Self.emptyCount, files))

        var config = engine.getConfig()
        config.optInRules?.append("empty_count")
        #expect(engine.generateDiff(proposedConfig: config).knowing([Self.emptyCount]).changes?.isEmpty == true)
    }
}
