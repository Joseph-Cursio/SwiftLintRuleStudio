//
//  LinkedCustomRulesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A custom rule can come from a config the file pulls in with `parent_config` or
//  `child_config`. SwiftLint 0.65.1 merges them, so the file's own lists can turn
//  that rule on and off by name, even a name of a rule SwiftLint has removed.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct LinkedCustomRulesTests {
    nonisolated private static let customRule = "custom_rules:\n  valid_docs:\n    regex: \"TODO\"\n"

    /// The `.swiftlint.yml` of a workspace holding `files`, keyed by their path in it, as Version Check loads it.
    private static func load(_ files: [String: String]) throws -> YAMLConfigurationEngine.YAMLConfig {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedCustomRulesTests-\(UUID().uuidString)", isDirectory: true)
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
        return try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(
            at: workspace.appendingPathComponent(".swiftlint.yml")
        )
    }

    private static func removals(from config: YAMLConfigurationEngine.YAMLConfig) -> [String] {
        MigrationAssistant()
            .detectMigrations(config: config, fromVersion: "0.65.0", toVersion: "0.65.1")
            .autoApplyableSteps.map(\.id)
    }

    @Test("A linked config's custom rule isn't taken for the removed rule of its name", arguments: [
        ["leaf.yml": customRule, ".swiftlint.yml": "parent_config: leaf.yml\ndisabled_rules: [valid_docs]\n"],
        ["leaf.yml": customRule, ".swiftlint.yml": "child_config: leaf.yml\nonly_rules: [valid_docs]\n"],
        // From the parent's own parent, outside the workspace.
        [
            "../Shared/base.yml": customRule,
            "../Shared/team.yml": "parent_config: base.yml\n",
            ".swiftlint.yml": "parent_config: ../Shared/team.yml\ndisabled_rules: [valid_docs]\n",
        ],
        // One of the workspace's own nested configs, pulled in by name.
        [
            "Sub/.swiftlint.yml": customRule,
            ".swiftlint.yml": "child_config: Sub/.swiftlint.yml\ndisabled_rules: [valid_docs]\n",
        ],
    ])
    func linkedCustomRuleIsNotRetired(files: [String: String]) throws {
        let config = try Self.load(files)
        #expect(config.linkedCustomRuleIds == ["valid_docs"])
        let report = VersionCompatibilityChecker().checkCompatibility(config: config, swiftLintVersion: "0.65.1")
        #expect(report.hasIssues == false)
        #expect(Self.removals(from: config).isEmpty)
        let health = ConfigurationHealthAnalyzer().analyze(config: config, knownRules: [])
        #expect(health.breakdown.noDeprecatedRules == 100)
    }

    /// SwiftLint 0.65.1 finds the parent each way. The path climbs out of the home folder to the test's own, so
    /// that nothing is written there.
    @Test("A parent named by the home folder is found", arguments: ["~", "${HOME}"])
    func parentNamedByHomeFolder(home: String) throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedCustomRulesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Self.customRule.write(to: folder.appendingPathComponent("base.yml"), atomically: true, encoding: .utf8)

        let homePath = home == "~"
            ? FileManager.default.homeDirectoryForCurrentUser.path
            : try #require(ProcessInfo.processInfo.environment["HOME"])
        let climb = String(repeating: "/..", count: homePath.split(separator: "/").count)
        let parent = home + climb + folder.appendingPathComponent("base.yml").path
        let config = try Self.load([
            ".swiftlint.yml": "parent_config: \(parent)\ndisabled_rules: [valid_docs]\n",
        ])
        #expect(config.linkedCustomRuleIds == ["valid_docs"])
        #expect(Self.removals(from: config).isEmpty)
    }

    @Test("Custom rules a YAML merge key brings in to a linked config count", arguments: [
        "<<: *shared", "<<: [*shared]",
    ])
    func mergedCustomRules(merge: String) throws {
        let config = try Self.load([
            "leaf.yml": "shared: &shared {valid_docs: {regex: \"TODO\"}}\ncustom_rules:\n  \(merge)\n",
            ".swiftlint.yml": "parent_config: leaf.yml\ndisabled_rules: [valid_docs]\n",
        ])
        #expect(config.linkedCustomRuleIds == ["valid_docs"])
        #expect(Self.removals(from: config).isEmpty)
    }

    @Test("A remote config's custom rules are read from the copy SwiftLint keeps, and unknown without one")
    func remoteConfig() throws {
        let address = "https://example.com/base.yml"
        let root = "parent_config: \(address)\ndisabled_rules: [valid_docs]\n"
        let cache = ".swiftlint/RemoteConfigCache/v1/https___example.com_base.yml.yml"
        #expect(try Self.load([".swiftlint.yml": root, cache: Self.customRule]).linkedCustomRuleIds == ["valid_docs"])
        #expect(try Self.load([".swiftlint.yml": root]).linkedCustomRuleIds.isEmpty)
    }

    /// SwiftLint 0.65.1 calls the name invalid in each of these.
    @Test("Without a custom rule of its name in reach, a removed rule is still removed", arguments: [
        [".swiftlint.yml": "parent_config: missing.yml\ndisabled_rules: [valid_docs]\n"],
        [
            "leaf.yml": "opt_in_rules: [empty_count]\n",
            ".swiftlint.yml": "parent_config: leaf.yml\ndisabled_rules: [valid_docs]\n",
        ],
        // Defined in a file nothing pulls in.
        ["leaf.yml": customRule, ".swiftlint.yml": "disabled_rules: [valid_docs]\n"],
    ])
    func removedRuleIsStillRemoved(files: [String: String]) throws {
        #expect(Self.removals(from: try Self.load(files)) == ["remove-valid_docs"])
    }

    @Test("A removed rule's settings go, and the linked custom rule stays in the list", arguments: [
        "only_rules", "disabled_rules",
    ])
    func settingsKeyIsStillRemoved(list: String) throws {
        var config = try Self.load([
            "leaf.yml": Self.customRule,
            ".swiftlint.yml": "parent_config: leaf.yml\nvalid_docs: error\n\(list): [valid_docs]\n",
        ])
        let plan = MigrationAssistant().detectMigrations(config: config, fromVersion: "0.65.0", toVersion: "0.65.1")
        #expect(plan.autoApplyableSteps.map(\.id) == ["remove-valid_docs"])

        MigrationAssistant().applyMigration(plan, to: &config)
        #expect((list == "only_rules" ? config.onlyRules : config.disabledRules) == ["valid_docs"])
        #expect(config.builtInRuleIdsAsWritten.isEmpty)
    }

    @Test("Saving the file writes nothing of the linked configs' rules")
    func linkedRulesAreNotWritten() throws {
        let root = "parent_config: leaf.yml\ndisabled_rules:\n  - valid_docs\n"
        let config = try Self.load(["leaf.yml": Self.customRule, ".swiftlint.yml": root])
        var plain = config
        plain.linkedCustomRuleIds = []
        #expect(try YAMLConfigurationEngine.serialize(config) == YAMLConfigurationEngine.serialize(plain))
    }
}
