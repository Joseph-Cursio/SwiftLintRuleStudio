//
//  ImpactSimulatorEmptyPathEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A simulation reads an empty path in `included` or `excluded` as SwiftLint does (#213): each layout is
//  linted by the real swiftlint binary, in the workspace and in the simulation's copy of it.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

nonisolated private let isSwiftLintInstalled = [
    "/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint",
].contains { FileManager.default.fileExists(atPath: $0) }

// @MainActor for the reason ImpactSimulatorShadowEndToEndTests gives.
@MainActor
@Suite(.enabled(if: isSwiftLintInstalled))
struct ImpactSimulatorEmptyPathEndToEndTests {
    /// A workspace with a line too long in each of ``sources``, its configs by their paths, and the
    /// sources SwiftLint reports.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let configs: [String: String]
        var violations = sources
    }

    nonisolated static let sources = ["Gen/G.swift", "Root.swift", "Sources/A.swift", "Sources/Sub/B.swift"]
    nonisolated static let inSources = ["Sources/A.swift", "Sources/Sub/B.swift"]

    nonisolated static let layouts = [
        Layout(testDescription: "the root config's included", configs: [".swiftlint.yml": "included: [Sources, '']\n"]),
        Layout(testDescription: "one on its own", configs: [".swiftlint.yml": "included: ''\n"]),
        Layout(
            testDescription: "beside an excluded folder",
            configs: [".swiftlint.yml": "included: ['']\nexcluded: [Gen]\n"],
            violations: ["Root.swift"] + inSources
        ),
        // SwiftLint takes no paths from a nested config.
        Layout(
            testDescription: "a nested config's included",
            configs: [".swiftlint.yml": "included: [Sources]\n", "Sources/.swiftlint.yml": "included: ['', Sub]\n"],
            violations: inSources
        ),
        Layout(
            testDescription: "a nested config's excluded",
            configs: [".swiftlint.yml": "included: [Sources]\n", "Sources/.swiftlint.yml": "excluded: ['', Sub]\n"],
            violations: inSources
        ),
        Layout(
            testDescription: "a parent config's included, which is that config's folder",
            configs: [".swiftlint.yml": "parent_config: Gen/base.yml\n", "Gen/base.yml": "included: ['']\n"],
            violations: ["Gen/G.swift"]
        ),
        Layout(
            testDescription: "a parent config's excluded",
            configs: [".swiftlint.yml": "parent_config: Gen/base.yml\n", "Gen/base.yml": "excluded: ''\n"],
            violations: ["Root.swift"] + inSources
        ),
        Layout(
            testDescription: "an included one drops the same folder from a parent config's excluded",
            configs: [".swiftlint.yml": "included: ['']\nparent_config: base.yml\n", "base.yml": "excluded: [.]\n"]
        ),
    ]

    @Test("a simulation counts what SwiftLint reports where a path is empty", arguments: layouts)
    func agreesWithSwiftLint(layout: Layout) async throws {
        // Not in the temp folder, where SwiftLint tells the root config's paths from its parent's.
        let base = URL.cachesDirectory.appending(path: "EmptyPathTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let long = "// " + String(repeating: "x", count: 130) + "\n"
        for (path, text) in layout.configs.merging(Self.sources.map { ($0, long) }, uniquingKeysWith: { $1 }) {
            let url = workspace.appending(path: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(relative(files, to: workspace) == layout.violations)

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(relative(Array(result.affectedFiles), to: workspace) == layout.violations)
    }

    /// `files`, each relative to the workspace or absolute, by their paths from it.
    private func relative(_ files: [String], to workspace: URL) -> [String] {
        files.map { file in
            file.hasPrefix("/") ? ConfigTreeDiscovery.path(of: URL(fileURLWithPath: file), from: workspace) : file
        }
        .sorted()
    }
}
