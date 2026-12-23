//
//  SimulatorExcludedAboveEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  An `excluded` entry that takes the folder holding the workspace, or matches anything in it, must not take
//  the simulation's copy of a folder further out, which a link leads to (#201). Each layout is linted by the
//  real swiftlint binary where it is and in the simulation's copy.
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
struct SimulatorExcludedAboveEndToEndTests {
    /// The workspace `<base>/top/ws`, which has a file with a line too long in `Sources`, and links to
    /// `<base>/kit`, `<base>/P.swift` and `<base>/top/.hidden`, which have the same.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let excluded: String
        /// Lines below `excluded`.
        var config = ""
        /// More configs, by their paths in `<base>`.
        var configs: [String: String] = [:]
        /// The files SwiftLint reports, but for the workspace's own.
        let outside: [String]
        var own = ["top/ws/Sources/A.swift"]

        var testDescription: String { "\(excluded) \(config)\(configs.keys.sorted().joined(separator: " "))" }
    }

    nonisolated static let further = ["P.swift", "kit/B.swift"]
    nonisolated static let withHidden = further + ["top/.hidden/C.swift"]

    nonisolated static let layouts = [
        Layout(excluded: "../.*", outside: further),
        Layout(excluded: "../*/P.swift", outside: withHidden),
        Layout(excluded: "../**/P.swift", outside: withHidden),
        Layout(excluded: "../**/B.swift", outside: withHidden),
        Layout(excluded: "../?swiftlint*", outside: withHidden),
        Layout(excluded: "../../TOP/.*", outside: further),
        Layout(excluded: "../../TOP/**/P.swift", outside: withHidden),
        // The configs above the workspace apply where they do for SwiftLint.
        Layout(
            excluded: "../.*",
            config: "parent_config: ../.swiftlint.yml\n",
            configs: ["top/.swiftlint.yml": "opt_in_rules: []\n", ".swiftlint.yml": "line_length: 200\n"],
            outside: []
        ),
        Layout(
            excluded: "../.*",
            configs: ["top/.swiftlint.yml": "line_length: 200\n", "kit/.swiftlint.yml": "line_length: 90\n"],
            outside: further
        ),
    ]

    /// Elsewhere SwiftLint finds nothing to lint with these.
    nonisolated static let layoutsUnderPrivate = layouts + [
        Layout(excluded: "..", outside: further, own: []),
        Layout(excluded: "../**", outside: further, own: []),
    ]

    @Test("an exclusion of what the folder holding the workspace has takes nothing further out", arguments: layouts)
    func furtherOut(layout: Layout) async throws {
        try await check(layout, in: .cachesDirectory)
    }

    @Test("so too under /private", arguments: layoutsUnderPrivate)
    func furtherOutUnderPrivate(layout: Layout) async throws {
        try await check(layout, in: FileManager.default.temporaryDirectory)
    }

    /// The container then stands for `<base>`, which SwiftLint doesn't get to looking for a config from the
    /// workspace. So it needs neither the config there, which may not even open, nor an end to the lookup.
    @Test("a config in the folder holding the workspace ends the lookup there", arguments: [false, true])
    func lookupEndsAboveWorkspace(hasConfigFurtherUp: Bool) throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "ExcludedAboveTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        let config = workspace.appending(path: ".swiftlint.yml")
        try write("excluded: [../.*]\n", to: config)
        try write("line_length: 200\n", to: base.appending(path: "top/.swiftlint.yml"))
        if hasConfigFurtherUp { try write("line_length: 90\n", to: base.appending(path: ".swiftlint.yml")) }

        let plan = try WorkspaceMirrorPlan.make(for: .make(workspaceRoot: workspace, rootConfig: config))
        #expect(plan.lintRoot == "top/ws")
        #expect(plan.configs.map(\.path) == ["top/.swiftlint.yml", "top/ws/.swiftlint.yml"])
        #expect(!plan.climbsPastContainer)
    }

    /// Has SwiftLint lint `layout` where it is, in a new folder in `holder`, and simulates it.
    private func check(_ layout: Layout, in holder: URL) async throws {
        let base = holder.appending(path: "ExcludedAboveTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = try makeWorkspace(layout, in: base)
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        let linted = relative(files, workspace: workspace, base: base)
        #expect(linted == (layout.outside + layout.own).sorted())

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(relative(Array(result.affectedFiles), workspace: workspace, base: base) == linted)
    }

    private func makeWorkspace(_ layout: Layout, in base: URL) throws -> URL {
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        let line = "// " + String(repeating: "x", count: 122) + "\n"
        for file in ["top/ws/Sources/A.swift", "top/.hidden/C.swift", "kit/B.swift", "P.swift"] {
            try write(line, to: base.appending(path: file))
        }
        let config = "excluded: [\"\(layout.excluded)\"]\n" + layout.config
        try write(config, to: workspace.appending(path: ".swiftlint.yml"))
        for (path, text) in layout.configs {
            try write(text, to: base.appending(path: path))
        }
        for (name, target) in ["K": "../../kit", "L.swift": "../../P.swift", "H": "../.hidden"] {
            let link = workspace.appending(path: name)
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: target)
        }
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
