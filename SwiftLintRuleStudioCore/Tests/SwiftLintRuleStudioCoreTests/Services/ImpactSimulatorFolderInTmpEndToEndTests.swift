//
//  ImpactSimulatorFolderInTmpEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  `/tmp` and `/var` are links into `/private`. For a workspace elsewhere that includes a folder there, the simulation
//  copies that folder, not all that is in `/tmp` (#330). Each layout is linted by the real swiftlint binary where it is
//  and in the simulation's copy.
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
struct ImpactSimulatorFolderInTmpEndToEndTests {
    /// A workspace in the caches folder with a file, and `<far>`, a folder in `/tmp` or `/var` with a file in `kit` and
    /// one in `kit/sub`, a link `K` to `kit`, and a file beside those.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let config: String
        /// `more.yml`, for the config that pulls it in.
        var more = ""
        let violations: [String]
    }

    nonisolated static let all = ["A.swift", "kit/K.swift", "kit/sub/S.swift"]

    nonisolated static let layouts = [
        Layout(
            testDescription: "a folder",
            config: "included: [., <far>/kit]\nexcluded: [none]\n",
            violations: all
        ),
        Layout(
            testDescription: "a folder by its path with /private, a folder in it once more",
            config: "included: [., /private<far>/kit, <far>/kit/sub]\nexcluded: [none]\n",
            violations: all
        ),
        Layout(
            testDescription: "a folder by its path on the data volume, an exclusion by its short one",
            config: "included: [., /System/Volumes/Data/private<far>/kit]\nexcluded: [<far>/kit/sub]\n",
            violations: ["A.swift", "kit/K.swift"]
        ),
        Layout(
            testDescription: "a child config's folder, an exclusion with /private",
            config: "included: [.]\nexcluded: [/private<far>/kit/sub]\nchild_config: more.yml\n",
            more: "included: [<far>/kit]\n",
            violations: ["A.swift", "kit/K.swift"]
        ),
        Layout(
            testDescription: "a folder past a link",
            config: "included: [., <far>/K/sub]\nexcluded: [none]\n",
            violations: ["A.swift", "kit/sub/S.swift"]
        ),
        Layout(
            testDescription: "a pattern",
            config: "included: [., \"<far>/k*\"]\nexcluded: [\"<far>/*/K.swift\"]\n",
            violations: ["A.swift", "kit/sub/S.swift"]
        ),
        Layout(
            testDescription: "an exclusion climbing to /private",
            config: "included: [., <far>/kit]\nexcluded: [<up>/private<far>/kit/sub]\n",
            violations: ["A.swift", "kit/K.swift"]
        ),
        Layout(
            testDescription: "a folder by a path climbing to /private, and by its short one",
            config: "included: [., <up>/private<far>/kit, <far>/kit]\nexcluded: [<far>/kit/sub]\n",
            violations: ["A.swift", "kit/K.swift"]
        ),
        Layout(
            testDescription: "an exclusion pattern with /private, which takes what SwiftLint lists in a folder",
            config: "included: [., <far>/kit]\nexcluded: [\"/private<far>/*/K.swift\"]\n",
            violations: ["A.swift", "kit/sub/S.swift"]
        ),
    ]

    @Test("a folder in /tmp or /var is linted as SwiftLint does", arguments: layouts, ["/tmp", nil])
    func countsFilesAsSwiftLintDoes(layout: Layout, holder: String?) async throws {
        let name = "FolderInTmpTests-\(UUID().uuidString)"
        let top = URL.cachesDirectory.appending(path: name, directoryHint: .isDirectory)
        // The temporary folder is in /var.
        let folder = holder ?? FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
        let far = URL(filePath: folder, directoryHint: .isDirectory).appending(path: name, directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: top)
            try? FileManager.default.removeItem(at: far)
        }
        let workspace = top.appending(path: "ws", directoryHint: .isDirectory)
        let climb = Array(repeating: "..", count: workspace.pathComponents.count - 1).joined(separator: "/")
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try write(long, to: workspace.appending(path: "A.swift"))
        for file in ["Beside.swift", "kit/K.swift", "kit/sub/S.swift"] {
            try write(long, to: far.appending(path: file))
        }
        try FileManager.default.createSymbolicLink(atPath: far.path + "/K", withDestinationPath: "kit")
        for (file, text) in [(".swiftlint.yml", "line_length: 40\n" + layout.config), ("more.yml", layout.more)] {
            let filled = text.replacingOccurrences(of: "<far>", with: far.path)
                .replacingOccurrences(of: "<up>", with: climb)
            try write(filled, to: workspace.appending(path: file))
        }
        func relative(_ files: [String]) -> [String] {
            files.map { file in
                let url = file.hasPrefix("/") ? URL(fileURLWithPath: file) : workspace.appending(path: file)
                let path = url.standardizedFileURL.path
                return [workspace, far].reduce(path) { $0.replacingOccurrences(of: $1.path + "/", with: "") }
            }
            .sorted()
        }

        let cache = CacheManager(cacheDirectory: top.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)
        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(relative(files) == layout.violations)

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(result.violationCount == layout.violations.count)
        #expect(relative(Array(result.affectedFiles)) == layout.violations)
    }

    @Test("an exclusion pattern that may match /private stops the simulation where the copy would differ", arguments: [
        // SwiftLint finds K.swift by the path without /private, which the pattern doesn't match.
        (included: "<far>/kit/K.swift", excluded: "/private<far>/*/K.swift"),
        // It lists the folder by the path with it.
        ("<far>/kit", "/private/**/K.swift"),
        ("<far>/kit", "/*/tmp/*/kit"),
    ])
    func refusesPatternForOtherSpelling(included: String, excluded: String) async throws {
        let name = "FolderInTmpTests-\(UUID().uuidString)"
        let workspace = URL.cachesDirectory.appending(path: name, directoryHint: .isDirectory)
        let far = URL(filePath: "/tmp", directoryHint: .isDirectory).appending(path: name, directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: workspace)
            try? FileManager.default.removeItem(at: far)
        }
        try write("let first = 1\n", to: workspace.appending(path: "A.swift"))
        try write("let second = 1\n", to: far.appending(path: "kit/K.swift"))
        let config = "included: [., \(included)]\nexcluded: [\"\(excluded)\"]\n"
            .replacingOccurrences(of: "<far>", with: far.path)
        try write(config, to: workspace.appending(path: ".swiftlint.yml"))

        let error = await #expect(throws: MirrorUnsupportedSetupError.self) {
            try await SimulationWorkspaceBuilder()
                .makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        }
        #expect(error?.reason.contains("differently in a copy of it") == true, "\(error?.reason ?? "")")
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }
}
