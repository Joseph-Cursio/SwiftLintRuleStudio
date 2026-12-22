//
//  ImpactSimulatorOutsideEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The simulation's copy of a folder that links lead to outside the workspace is inside the folder that
//  stands for the one holding the workspace. SwiftLint must not give it the configuration there, which isn't
//  above the real folder (#210). Each layout is linted by the real swiftlint binary where it is and in the
//  simulation's copy.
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
struct ImpactSimulatorOutsideEndToEndTests {
    /// `<base>/top/ws` with a link in it to `<base>/zoo`, and which files SwiftLint finds a line too long in.
    /// Each folder has a file with a line of 95 characters and one with 105.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// Below a `line_length` of 99.
        let config: String
        var link = "zoo"
        /// `top/.swiftlint.yml`.
        var above = "line_length: 90\n"
        /// More configs, by their paths in `<base>`.
        var configs: [String: String] = [:]
        let violations: [String]
    }

    nonisolated static let ownLimit = ["top/ws/Sources/Long.swift", "zoo/Long.swift"]
    nonisolated static let withKit = ["top/Kit/Long.swift", "top/Kit/Middling.swift"] + ownLimit

    nonisolated static let layouts = [
        Layout(
            testDescription: "the config above the workspace is its parent config",
            config: "excluded: [Nope]\nparent_config: ../.swiftlint.yml\n",
            violations: ownLimit
        ),
        Layout(
            testDescription: "it is the parent config of its parent config",
            config: "excluded: [Nope]\nparent_config: base.yml\n",
            configs: ["top/ws/base.yml": "parent_config: ../.swiftlint.yml\n"],
            violations: ownLimit
        ),
        Layout(
            testDescription: "the link leads to a file",
            config: "excluded: [Nope]\nparent_config: ../.swiftlint.yml\n",
            link: "zoo/Long.swift",
            violations: ownLimit
        ),
        Layout(
            testDescription: "it is another config, which SwiftLint applies to the folder beside the workspace",
            config: "included: [Sources, ../Kit]\nexcluded: [Nope]\n",
            violations: withKit
        ),
        Layout(
            testDescription: "the outside folder has a config above it",
            config: "included: [Sources, ../Kit]\nexcluded: [Nope]\n",
            configs: [".swiftlint.yml": "line_length: 200\n"],
            violations: withKit.filter { !$0.hasPrefix("zoo/") }
        ),
        Layout(
            testDescription: "the outside folder has a config in it",
            config: "included: [Sources, ../Kit]\nexcluded: [Nope]\nparent_config: ../.swiftlint.yml\n",
            configs: ["zoo/.swiftlint.yml": "line_length: 200\n", "top/Kit/.swiftlint.yml": "line_length: 90\n"],
            violations: withKit.filter { !$0.hasPrefix("zoo/") }
        ),
    ]

    @Test("a folder outside the one holding the workspace gets no configuration from it", arguments: layouts)
    func outsideFolderKeepsItsConfiguration(layout: Layout) async throws {
        try await check(layout, in: FileManager.default.temporaryDirectory)
    }

    @Test("so too for a workspace that isn't under /private", arguments: layouts)
    func outsidePrivate(layout: Layout) async throws {
        try await check(layout, in: .cachesDirectory)
    }

    /// Has SwiftLint lint `layout` where it is, in a new folder in `holder`, and simulates it.
    private func check(_ layout: Layout, in holder: URL) async throws {
        let base = holder.appending(path: "OutsideFolderTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = try makeWorkspace(layout, in: base)
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(relative(files, workspace: workspace, base: base) == layout.violations)

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(relative(Array(result.affectedFiles), workspace: workspace, base: base) == layout.violations)
    }

    private func makeWorkspace(_ layout: Layout, in base: URL) throws -> URL {
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        for folder in ["top/ws/Sources", "top/Kit", "zoo"] {
            for (name, length) in [("Middling", 95), ("Long", 105)] {
                let comment = "// " + String(repeating: "x", count: length - 3) + "\n"
                try write(comment, to: base.appending(path: "\(folder)/\(name).swift"))
            }
        }
        let own = ["top/ws/.swiftlint.yml": "line_length: 99\n" + layout.config, "top/.swiftlint.yml": layout.above]
        for (path, text) in own.merging(layout.configs, uniquingKeysWith: { $1 }) {
            try write(text, to: base.appending(path: path))
        }
        let name = layout.link.hasSuffix(".swift") ? "Outside.swift" : "Outside"
        try FileManager.default.createSymbolicLink(
            atPath: workspace.appending(path: "Sources/\(name)").path,
            withDestinationPath: "../../../\(layout.link)"
        )
        return workspace
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `files`, each relative to the workspace or absolute, by their paths from `base`.
    private func relative(_ files: [String], workspace: URL, base: URL) -> [String] {
        files.map { file in
            let url = file.hasPrefix("/") ? URL(fileURLWithPath: file) : workspace.appending(path: file)
            return ConfigTreeDiscovery.path(of: url.standardizedFileURL, from: base)
        }
        .sorted()
    }
}
