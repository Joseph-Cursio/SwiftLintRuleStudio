//
//  RejectedConfigurationSimulationTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A simulation of a workspace whose configuration SwiftLint rejects says so, rather than count
//  violations that turning the rule on wouldn't show. Drives the real swiftlint binary.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct RejectedConfigurationSimulationTests {
    /// A workspace `ws`, and what beside or in it makes SwiftLint reject its configuration, or not.
    struct Setup: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The workspace's own config, before the rule is turned on.
        let root: String
        var others: [String: String] = [:]
        /// What the refusal names; nil where SwiftLint takes the configuration.
        var refusal: String?
    }

    nonisolated static let rejected: [Setup] = [
        Setup(
            testDescription: "a config that pulls in itself",
            root: "child_config: .swiftlint.yml\n",
            refusal: ".swiftlint.yml pulls in itself"
        ),
        Setup(
            testDescription: "a cycle through a parent",
            root: "parent_config: ../base.yml\n",
            others: ["base.yml": "parent_config: ws/.swiftlint.yml\n"],
            refusal: ".swiftlint.yml and ../base.yml pull each other in"
        ),
        Setup(
            testDescription: "a parent with another child, which isn't there",
            root: "parent_config: ../base.yml\n",
            others: ["base.yml": "child_config: other.yml\n"],
            refusal: "../base.yml has more than one child"
        ),
        Setup(
            testDescription: "a child with another parent",
            root: "child_config: last.yml\n",
            others: ["ws/last.yml": "parent_config: ../base.yml\n", "base.yml": ""],
            refusal: "last.yml has more than one parent"
        ),
        Setup(
            testDescription: "one missing file as both parent and child",
            root: "parent_config: gone.yml\nchild_config: gone.yml\n",
            refusal: ".swiftlint.yml and gone.yml pull each other in"
        ),
        Setup(
            testDescription: "clashing lists in a parent",
            root: "parent_config: ../base.yml\n",
            others: ["base.yml": "only_rules: force_cast\nenabled_rules: [empty_count]\n"],
            refusal: "../base.yml has `only_rules` together with"
        ),
        Setup(
            testDescription: "a rule configured under two names",
            root: "variable_name: error\nidentifier_name:\n  min_length: 2\n",
            refusal: ".swiftlint.yml has settings for `identifier_name` under more than one of its names"
        ),
        Setup(
            testDescription: "a config that isn't YAML",
            root: "line_length: [\n",
            refusal: ".swiftlint.yml can't be opened, or isn't valid YAML"
        ),
    ]

    nonisolated static let accepted: [Setup] = [
        Setup(
            testDescription: "a parent that names the workspace's config as its child",
            root: "parent_config: ../base.yml\n",
            others: ["base.yml": "child_config: ws/.swiftlint.yml\n"]
        ),
        Setup(
            testDescription: "lists in a parent that SwiftLint reads as empty",
            root: "parent_config: ../base.yml\n",
            others: ["base.yml": "only_rules: []\ndisabled_rules: [todo]\nopt_in_rules:\nenabled_rules: [todo]\n"]
        ),
        Setup(
            testDescription: "references of a nested config, which SwiftLint doesn't follow",
            root: "disabled_rules: [todo]\n",
            others: ["ws/Sources/.swiftlint.yml": "child_config: .swiftlint.yml\n"]
        ),
    ]

    private static let ruleId = "explicit_top_level_acl"
    nonisolated private static let isSwiftLintAvailable = ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint"]
        .contains { FileManager.default.fileExists(atPath: $0) }

    /// Makes `setup` outside the temp folder: under `/private` SwiftLint finds the config it rejected again as a
    /// nested one, and applies its lists after all.
    private func withWorkspace(of setup: Setup, _ body: (URL) async throws -> Void) async throws {
        let base = URL.cachesDirectory
            .appending(path: "RejectedConfigurationTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let sources = ["ws/Sources/A.swift": "struct First {}\n", "ws/Sources/B.swift": "struct Second {}\n"]
        let configs = setup.others.merging(["ws/.swiftlint.yml": setup.root]) { $1 }
        for (path, content) in configs.merging(sources, uniquingKeysWith: { $1 }) {
            let file = base.appending(path: path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: file, atomically: true, encoding: .utf8)
        }
        try await body(base.appending(path: "ws", directoryHint: .isDirectory))
    }

    private func makeCLI(in workspace: URL) -> SwiftLintCLIActor {
        let cache = workspace.deletingLastPathComponent().appending(path: "cache", directoryHint: .isDirectory)
        return SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: cache))
    }

    private func simulate(in workspace: URL) async throws -> RuleImpactResult {
        let batch = try await ImpactSimulator(swiftLintCLI: makeCLI(in: workspace)).simulateRules(
            ruleIds: [Self.ruleId],
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            classification: RuleClassification(optInRuleIds: [Self.ruleId])
        )
        return try #require(batch.results.first)
    }

    /// The violations SwiftLint gives in `workspace` once the rule is turned on in its config, `root`.
    private func countAfterTurningOn(in workspace: URL, root: String) async throws -> Int {
        try "\(root)opt_in_rules: [\(Self.ruleId)]\n"
            .write(to: workspace.appending(path: ".swiftlint.yml"), atomically: true, encoding: .utf8)
        let report = try await makeCLI(in: workspace).executeLintCommand(configPath: nil, workspacePath: workspace)
        let violations = try #require(JSONSerialization.jsonObject(with: report) as? [[String: Any]])
        return violations.count { $0["rule_id"] as? String == Self.ruleId }
    }

    @Test("a rule isn't counted where SwiftLint rejects the configuration", arguments: rejected)
    func rejectedConfiguration(setup: Setup) async throws {
        try await withWorkspace(of: setup) { workspace in
            let result = try await simulate(in: workspace)

            guard case .failed(let reason) = result.measurement else {
                Issue.record("Counted \(result.violationCount)")
                return
            }
            #expect(reason?.contains("SwiftLint rejects this workspace's configuration") == true)
            #expect(try reason?.contains(#require(setup.refusal)) == true, "\(reason ?? "")")
            guard Self.isSwiftLintAvailable else { return }
            #expect(try await countAfterTurningOn(in: workspace, root: setup.root) == 0)
        }
    }

    @Test(
        "a rule is counted where SwiftLint takes the configuration",
        .enabled(if: isSwiftLintAvailable),
        arguments: accepted
    )
    func acceptedConfiguration(setup: Setup) async throws {
        try await withWorkspace(of: setup) { workspace in
            let result = try await simulate(in: workspace)

            #expect(result.isMeasured)
            #expect(result.violationCount == 2)
            #expect(try await countAfterTurningOn(in: workspace, root: setup.root) == 2)
        }
    }
}
