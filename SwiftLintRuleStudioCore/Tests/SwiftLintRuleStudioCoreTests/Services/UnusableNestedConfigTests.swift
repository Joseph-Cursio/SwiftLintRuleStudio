//
//  UnusableNestedConfigTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A nested config SwiftLint can't use fails a simulation, by name, where SwiftLint needs it, and is
//  no matter elsewhere. Drives the real swiftlint binary.
//

import Foundation
import SwiftLintCLIBackend
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct UnusableNestedConfigTests {
    nonisolated private static let clash = "only_rules: [force_cast]\ndisabled_rules: [todo]\n"
    nonisolated private static let notYAML = "line_length: [\n"
    nonisolated private static let listAsKey = "? [a, b]\n: c\n"
    nonisolated private static let tooDeep = String(repeating: "- ", count: 500) + "a\n"
    nonisolated private static let twice = "variable_name: error\nidentifier_name: error\n"
    /// Written in Latin-1, as `simulate` does, the comment isn't UTF-8.
    nonisolated private static let notUTF8 = "disabled_rules: [todo] # café\n"
    private static let ruleIds = ["explicit_top_level_acl", "identifier_name"]
    nonisolated private static let isSwiftLintAvailable = ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint"]
        .contains { FileManager.default.fileExists(atPath: $0) }

    /// Counts the lints asked of the real backend.
    private actor CountingCLI: SwiftLintCLIProtocol {
        let backend: SwiftLintCLIActor
        private(set) var lints = 0

        init(backend: SwiftLintCLIActor) { self.backend = backend }

        func detectSwiftLintPath() async throws -> URL { try await backend.detectSwiftLintPath() }
        func getVersion() async throws -> String { try await backend.getVersion() }
        func executeRulesCommand() async throws -> Data { try await backend.executeRulesCommand() }

        func executeRuleDetailCommand(ruleId: String) async throws -> Data {
            try await backend.executeRuleDetailCommand(ruleId: ruleId)
        }

        func generateDocsForRule(ruleId: String) async throws -> String {
            try await backend.generateDocsForRule(ruleId: ruleId)
        }

        func executeLintCommand(configPath: URL?, workspacePath: URL) async throws -> Data {
            try await backend.executeLintCommand(configPath: configPath, workspacePath: workspacePath)
        }

        func executeSimulationLintCommand(workspacePath: URL, onlyRule: String?) async throws -> Data {
            lints += 1
            return try await backend.executeSimulationLintCommand(workspacePath: workspacePath, onlyRule: onlyRule)
        }
    }

    /// Simulates ``ruleIds`` in a workspace of `configs`, with a Swift file in `Sources` and in `Vendor`.
    /// `links` go in the workspace, each to a path from its folder.
    private func simulate(
        _ configs: [String: String],
        links: [String: String] = [:]
    ) async throws -> (results: [RuleImpactResult], lints: Int) {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "UnusableNestedConfigTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let sources = ["Sources/A.swift": "let a = 1\n", "Vendor/V.swift": "let v = 1\n"]
        for (path, content) in configs.merging(sources, uniquingKeysWith: { $1 }) {
            let file = workspace.appending(path: path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: file, atomically: true, encoding: .isoLatin1)
        }
        for (link, target) in links {
            try FileManager.default.createSymbolicLink(
                atPath: workspace.appending(path: link).path,
                withDestinationPath: target
            )
        }
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = CountingCLI(backend: SwiftLintCLIActor(cacheManager: cache))
        let batch = try await ImpactSimulator(swiftLintCLI: cli).simulateRules(
            ruleIds: Self.ruleIds,
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            classification: RuleClassification(optInRuleIds: ["explicit_top_level_acl"])
        )
        return (batch.results, await cli.lints)
    }

    @Test(
        "one SwiftLint needs fails every rule, naming the file and what is wrong with it, after one lint",
        .enabled(if: isSwiftLintAvailable),
        arguments: [
            (clash, "It has `only_rules` together with `opt_in_rules` or `disabled_rules`."),
            (twice, "It has settings for `identifier_name` under more than one of the rule's names."),
            (notYAML, "It isn't valid YAML."),
            (listAsKey, "It has a list or a mapping where a key should be."),
            (tooDeep, "Its lists and mappings are nested too deeply."),
            (notUTF8, "It isn't UTF-8 text."),
        ]
    )
    func needed(nested: String, problem: String) async throws {
        let (results, lints) = try await simulate([
            ".swiftlint.yml": "disabled_rules: [todo]\n",
            "Vendor/.swiftlint.yml": nested,
        ])

        let expected = "SwiftLint stops with an error on Vendor/.swiftlint.yml, so there is nothing to simulate. "
            + "\(problem) Fix that to simulate."
        #expect(results.map(\.measurement) == [.failed(reason: expected), .failed(reason: expected)])
        #expect(lints == 1)
    }

    @Test(
        "one SwiftLint doesn't need is no matter",
        .enabled(if: isSwiftLintAvailable),
        arguments: [clash, twice, notYAML, listAsKey, tooDeep, notUTF8]
    )
    func notNeeded(nested: String) async throws {
        let (results, _) = try await simulate([
            ".swiftlint.yml": "excluded: [Vendor]\n",
            "Vendor/.swiftlint.yml": nested,
        ])

        #expect(results.map(\.affectedFiles) == [["Sources/A.swift"], ["Sources/A.swift"]])
    }

    @Test("one above a workspace in /tmp or /var, which SwiftLint reads, is named", .enabled(if: isSwiftLintAvailable))
    func above() async throws {
        let (results, lints) = try await simulate(["../.swiftlint.yml": Self.clash])

        guard case .failed(let reason) = results.first?.measurement else {
            Issue.record("Not failed")
            return
        }
        #expect(reason?.hasPrefix("SwiftLint stops with an error on ../.swiftlint.yml, so") == true)
        #expect(lints == 1)
    }

    @Test("one above two linked folders outside the workspace is named once", .enabled(if: isSwiftLintAvailable))
    func aboveTwoLinks() async throws {
        let (results, _) = try await simulate(
            [
                // With `excluded` set, SwiftLint follows links.
                ".swiftlint.yml": "excluded: [Docs]\n",
                "../kit/.swiftlint.yml": Self.clash,
                "../kit/One/A.swift": "let one = 1\n",
                "../kit/Two/B.swift": "let two = 2\n",
            ],
            links: ["LinkOne": "../kit/One", "LinkTwo": "../kit/Two"]
        )

        guard case .failed(let reason) = results.first?.measurement else {
            Issue.record("Not failed")
            return
        }
        #expect(reason?.hasPrefix("SwiftLint stops with an error on ../kit/.swiftlint.yml, so") == true)
    }

    @Test("where SwiftLint doesn't say which, each that has the problem is named", .enabled(if: isSwiftLintAvailable))
    func several() async throws {
        let (results, _) = try await simulate([
            "Sources/.swiftlint.yml": Self.clash,
            "Sources/Sub/.swiftlint.yml": Self.notYAML,
            "Vendor/.swiftlint.yml": Self.clash,
        ])

        guard case .failed(let reason) = results.first?.measurement else {
            Issue.record("Not failed")
            return
        }
        #expect(reason?.contains("one of these files: Sources/.swiftlint.yml, Vendor/.swiftlint.yml,") == true)
    }
}
