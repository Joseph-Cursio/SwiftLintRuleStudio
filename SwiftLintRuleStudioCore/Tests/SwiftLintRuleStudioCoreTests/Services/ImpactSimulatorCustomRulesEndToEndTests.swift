//
//  ImpactSimulatorCustomRulesEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Simulating `custom_rules` counts what the custom rules would report once it is on, those a linked
//  config defines included. Drives the real swiftlint binary.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct ImpactSimulatorCustomRulesEndToEndTests {

    // MARK: - Helpers

    nonisolated private func isSwiftLintAvailable() -> Bool {
        ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint"]
            .contains { FileManager.default.fileExists(atPath: $0) }
    }

    private func makeTempFolder() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomRulesEndToEndTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    private func makeCLI() throws -> SwiftLintCLIActor {
        let cacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomRulesEndToEndTests", isDirectory: true)
            .appendingPathComponent("cache-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        return SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: cacheDir))
    }

    private func simulate(_ ruleId: String, in workspace: URL) async throws -> RuleImpactResult {
        let simulator = try ImpactSimulator(swiftLintCLI: makeCLI())
        return try await simulator.simulateRule(
            ruleId: ruleId,
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appendingPathComponent(".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
    }

    /// Turns `custom_rules` on in the workspace, and lints it: those of `ruleIds` that SwiftLint reports.
    private func reportedAfterEnabling(in workspace: URL, of ruleIds: [String]) async throws -> [String] {
        let config = workspace.appendingPathComponent(".swiftlint.yml")
        var changed = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: config)
        changed.turnOnRule("custom_rules", kind: .standard)
        try YAMLConfigurationEngine.save(changed, to: config, createBackup: false)
        let linted = try await makeCLI().executeLintCommand(configPath: nil, workspacePath: workspace)
        let output = try #require(String(bytes: linted, encoding: .utf8))
        return ruleIds.filter(output.contains)
    }

    // MARK: - Tests

    @Test("custom_rules counts the violations of every custom rule, which SwiftLint reports by their own names")
    func customRules() async throws {
        guard isSwiftLintAvailable() else { return }
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try write(
            "disabled_rules:\n  - custom_rules\ncustom_rules:\n  no_number:\n    regex: \"NSNumber\"\n"
                + "    message: \"no NSNumber\"\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        try write(
            "import Foundation\nlet x = NSNumber(value: 1)\nlet y = NSNumber(value: 2)\n",
            to: workspace.appendingPathComponent("Sources/A.swift")
        )

        let result = try await simulate("custom_rules", in: workspace)

        #expect(result.isMeasured)
        #expect(result.violationCount == 2)
        #expect(result.violations.allSatisfy { $0.ruleID == "no_number" })
    }

    @Test("custom_rules counts a parent config's custom rules, and turning it on gives that count", arguments: [
        ("only_rules: [colon]\n", ""),
        ("only_rules: [colon]\n", "disabled_rules: [no_data]\n"),
        ("", "only_rules: [colon]\n"),
    ])
    func parentsCustomRules(parent: String, own: String) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appendingPathComponent("ws")
        let config = workspace.appendingPathComponent(".swiftlint.yml")
        let customRules = "custom_rules:\n  no_number: {regex: NSNumber}\n  no_data: {regex: NSData}\n"
        try write(parent + customRules, to: base.appendingPathComponent("team.yml"))
        try write("parent_config: ../team.yml\n" + own, to: config)
        try write("let a: NSNumber = 1\nlet b: NSData?\n", to: workspace.appendingPathComponent("Sources/A.swift"))
        let expected = own.contains("no_data") ? ["no_number"] : ["no_data", "no_number"]

        let before = try await simulate("custom_rules", in: workspace)
        #expect(Set(before.violations.map(\.ruleID)) == Set(expected))

        #expect(try await reportedAfterEnabling(in: workspace, of: ["no_data", "no_number"]) == expected)
    }

    @Test("Only what Enable starts is counted: not a custom rule of a child config that leaves custom_rules off")
    func childLeavesCustomRulesOff() async throws {
        guard isSwiftLintAvailable() else { return }
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let files = [
            ".swiftlint.yml": "child_config: strict.yml\nonly_rules: [colon]\n"
                + "custom_rules:\n  no_number: {regex: One}\n",
            "strict.yml": "child_config: last.yml\ndisabled_rules: [custom_rules]\n",
            "last.yml": "custom_rules:\n  no_data: {regex: Two}\n",
            "Sources/A.swift": "let markOne = 1\nlet markTwo = 2\n",
        ]
        for (name, text) in files { try write(text, to: workspace.appendingPathComponent(name)) }

        let result = try await simulate("custom_rules", in: workspace)
        #expect(result.violations.map(\.ruleID) == ["no_number"])
        #expect(try await reportedAfterEnabling(in: workspace, of: ["no_data", "no_number"]) == ["no_number"])
    }

    @Test("A folder's config that is a link to the workspace's own is counted as Enable changes it")
    func linkToOwnConfig() async throws {
        guard isSwiftLintAvailable() else { return }
        let base = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appendingPathComponent("ws")
        try write("custom_rules:\n  no_number: {regex: One}\n", to: base.appendingPathComponent("team.yml"))
        try write(
            "parent_config: ../team.yml\nonly_rules: [colon]\n",
            to: workspace.appendingPathComponent(".swiftlint.yml")
        )
        try write("let markOne = 1\n", to: workspace.appendingPathComponent("A.swift"))
        try write("let markOne = 1\n", to: workspace.appendingPathComponent("Sources/B.swift"))
        try FileManager.default.createSymbolicLink(
            atPath: workspace.appendingPathComponent("Sources/.swiftlint.yml").path,
            withDestinationPath: "../.swiftlint.yml"
        )

        let result = try await simulate("custom_rules", in: workspace)
        #expect(result.affectedFiles.sorted() == ["A.swift", "Sources/B.swift"])
    }

    /// The first example of issue 340: a comment that a save made part of the regex, so that the rule found nothing.
    private static let commentAfterRegex = """
    custom_rules:
        no_foo:
            regex: |-
                foo\\ as
            # see the guide
    trailing_whitespace: error

    """

    @Test("SwiftLint still reports a custom rule after a save, where a comment follows its regex")
    func commentAfterRegexSaved() async throws {
        guard isSwiftLintAvailable() else { return }
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let config = workspace.appendingPathComponent(".swiftlint.yml")
        try write("let ab = foo as! Int\n", to: workspace.appendingPathComponent("A.swift"))
        try write(Self.commentAfterRegex, to: config)
        let before = try await makeCLI().executeLintCommand(configPath: nil, workspacePath: workspace)
        try #require(String(bytes: before, encoding: .utf8)?.contains("no_foo") == true)

        var changed = try YAMLConfigurationEngine.loadConfig(at: config)
        changed.turnOnRule("empty_count", kind: .optIn)
        try YAMLConfigurationEngine.save(changed, to: config, createBackup: false)

        let after = try await makeCLI().executeLintCommand(configPath: nil, workspacePath: workspace)
        #expect(String(bytes: after, encoding: .utf8)?.contains("no_foo") == true)
    }

    @Test("Rule Audit counts a custom rule where a comment follows its regex", arguments: [
        ".swiftlint.yml", "Sources/.swiftlint.yml", "parent.yml", "child.yml",
    ])
    func commentAfterRegexAudited(place: String) async throws {
        guard isSwiftLintAvailable() else { return }
        let workspace = try makeTempFolder()
        defer { try? FileManager.default.removeItem(at: workspace) }
        var files = [
            ".swiftlint.yml": "parent_config: parent.yml\nchild_config: child.yml\ndisabled_rules: [custom_rules]\n",
            "parent.yml": "reporter: json\n",
            "child.yml": "reporter: json\n",
            "Sources/A.swift": "let ab = foo as! Int\n",
        ]
        files[place, default: ""] += Self.commentAfterRegex
        for (name, text) in files { try write(text, to: workspace.appendingPathComponent(name)) }

        let result = try await simulate("custom_rules", in: workspace)

        #expect(result.violations.map(\.ruleID) == ["no_foo"])
    }
}
