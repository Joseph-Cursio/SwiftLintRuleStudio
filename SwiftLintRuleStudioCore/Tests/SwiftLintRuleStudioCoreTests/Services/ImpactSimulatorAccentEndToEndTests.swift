//
//  ImpactSimulatorAccentEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Where a folder's name on the way to the workspace is stored with an accented letter as one character,
//  SwiftLint applies a configuration above the workspace, and its `excluded` entries match nothing (#209).
//  With any accent or emoji in the path, an entry naming a file misses it (#195).
//  Each layout is linted by the real swiftlint binary where it is and in the simulation's copy.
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
struct ImpactSimulatorAccentEndToEndTests {
    /// A workspace, and which files SwiftLint finds a line too long in. `Sources` and `Gen` there each have a
    /// file with a line of 95 characters and one with 105.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The workspace's path in the base folder.
        let workspace: String
        /// Below a `line_length` of 99.
        var config = "excluded: [Nope]\n"
        /// More configs, by their paths in the base folder.
        var configs = ["up/.swiftlint.yml": "line_length: 90\n"]
        /// Files besides, by their paths in the workspace, with a line of 105.
        var files: [String] = []
        /// Links, by their paths in the workspace, and where they lead.
        var links: [String: String] = [:]
        let violations: [String]
    }

    /// An accented letter as one character, and as a letter and a mark.
    nonisolated static let composed = "D\u{E9}v"
    nonisolated static let decomposed = "De\u{301}v"

    nonisolated static let ownLimit = ["Gen/Long.swift", "Sources/Long.swift"]
    nonisolated static let limitAbove = [
        "Gen/Long.swift", "Gen/Middling.swift", "Sources/Long.swift", "Sources/Middling.swift",
    ]

    nonisolated static let layouts = [
        Layout(testDescription: "no accent", workspace: "up/Dev/ws", violations: ownLimit),
        Layout(testDescription: "an accent above", workspace: "up/\(composed)/ws", violations: limitAbove),
        Layout(testDescription: "in the workspace's name", workspace: "up/\(composed)", violations: limitAbove),
        Layout(testDescription: "in both", workspace: "up/\(composed)/\(composed)", violations: limitAbove),
        Layout(testDescription: "as a letter and a mark", workspace: "up/\(decomposed)/ws", violations: ownLimit),
        Layout(
            testDescription: "nothing excluded",
            workspace: "up/\(composed)/ws",
            config: "included: [Sources, Gen]\n",
            violations: ownLimit
        ),
        Layout(
            testDescription: "the nearest configuration above counts",
            workspace: "up/\(composed)/ws",
            configs: [
                "up/.swiftlint.yml": "line_length: 90\n", "up/\(composed)/.swiftlint.yml": "line_length: 200\n",
            ],
            violations: []
        ),
        Layout(
            testDescription: "a configuration in a subfolder keeps its files",
            workspace: "up/\(composed)/ws",
            configs: [
                "up/.swiftlint.yml": "line_length: 90\n", "up/\(composed)/ws/Gen/.swiftlint.yml": "line_length: 200\n",
            ],
            violations: ["Sources/Long.swift", "Sources/Middling.swift"]
        ),
        Layout(
            testDescription: "one the configuration pulls in is passed over",
            workspace: "up/\(composed)/ws",
            config: "excluded: [Nope]\nparent_config: ../../.swiftlint.yml\n",
            violations: ownLimit
        ),
        Layout(
            testDescription: "an excluded folder is linted all the same, the accent above",
            workspace: "up/\(composed)/ws",
            config: "excluded: [Gen]\n",
            configs: [:],
            violations: ownLimit
        ),
        Layout(
            testDescription: "and in the workspace's name",
            workspace: "up/\(composed)",
            config: "excluded: [Gen]\n",
            configs: [:],
            violations: ownLimit
        ),
        Layout(
            testDescription: "and in the excluded folder's own",
            workspace: "up/ws",
            config: "excluded: [\(composed), Gen]\n",
            files: ["\(composed)/A.swift"],
            violations: ["\(composed)/A.swift", "Sources/Long.swift"]
        ),
        // SwiftLint spells what is behind a link as a `URL` does, so there the exclusion matches.
        Layout(
            testDescription: "a loop SwiftLint gets out of the second time round",
            workspace: "up/\(composed)/ws",
            config: "excluded: [Gen]\n",
            configs: [:],
            links: ["Gen/loop": ".."],
            violations: ownLimit
        ),
        Layout(
            testDescription: "one it pulls in from the folder above doesn't hide the next",
            workspace: "up/\(composed)/ws",
            config: "excluded: [Nope]\nparent_config: ../.swiftlint.yml\n",
            configs: ["up/.swiftlint.yml": "line_length: 90\n", "up/\(composed)/.swiftlint.yml": "opt_in_rules: []\n"],
            violations: limitAbove
        ),
        Layout(
            testDescription: "an excluded file is linted under a letter and a mark",
            workspace: "up/\(decomposed)/ws",
            config: "excluded: [Gen/Long.swift]\n",
            violations: ownLimit
        ),
        Layout(
            testDescription: "and under an emoji",
            workspace: "up/\u{1F600}/ws",
            config: "excluded: [Gen/Long.swift]\n",
            violations: ownLimit
        ),
        Layout(
            testDescription: "a linked folder without the accent keeps to the exclusions",
            workspace: "up/\(composed)/ws",
            config: "excluded: [../../kit/Gen]\n",
            configs: [:],
            files: ["../../kit/A.swift", "../../kit/Gen/A.swift"],
            links: ["kit": "../../kit"],
            violations: ownLimit + ["up/kit/A.swift"]
        ),
        Layout(
            testDescription: "a linked folder with one doesn't, the workspace without",
            workspace: "up/Dev/ws",
            config: "excluded: [../../\(composed)/Gen]\n",
            configs: [:],
            files: ["../../\(composed)/Gen/A.swift"],
            links: ["kit": "../../\(composed)"],
            violations: ownLimit + ["up/\(composed)/Gen/A.swift"]
        ),
        Layout(
            testDescription: "nor does one beside the workspace",
            workspace: "up/ws",
            config: "excluded: [../\(composed)/Gen]\n",
            configs: [:],
            files: ["../\(composed)/Gen/A.swift"],
            links: ["kit": "../\(composed)"],
            violations: ownLimit + ["up/\(composed)/Gen/A.swift"]
        ),
    ]

    @Test("a workspace with an accent in its path is counted as SwiftLint reads it", arguments: layouts)
    func accents(layout: Layout) async throws {
        let base = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = try makeWorkspace(layout, in: base)
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(Set(relative(files, to: workspace, in: base)).sorted() == layout.violations)

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(result.violationCount == files.count)
        #expect(relative(Array(result.affectedFiles), to: workspace, in: base) == layout.violations)
    }

    /// SwiftLint reads the link's path short, so the exclusion misses it, and goes round until it crashes; in
    /// the sandboxed edition that would be the app.
    @Test("a loop SwiftLint doesn't get out of is refused")
    func endlessLoop() async throws {
        let base = try makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let layout = Layout(
            testDescription: "loop",
            workspace: "\(Self.composed)/ws",
            config: "excluded: [Gen/loop]\n",
            links: ["Gen/loop": ".."],
            violations: []
        )
        let workspace = try makeWorkspace(layout, in: base)

        await #expect(throws: MirrorUnsupportedSetupError.self) {
            let shadow = try await SimulationWorkspaceBuilder()
                .makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
            shadow.cleanup()
        }
    }

    /// A new folder that isn't in the temporary one: under `/private` SwiftLint goes above any workspace.
    private func makeBase() throws -> URL {
        let base = URL.cachesDirectory.appending(path: "AccentTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private func makeWorkspace(_ layout: Layout, in base: URL) throws -> URL {
        for folder in ["Sources", "Gen"] {
            for (name, length) in [("Middling", 95), ("Long", 105)] {
                try write(line(of: length), to: "\(layout.workspace)/\(folder)/\(name).swift", in: base)
            }
        }
        for file in layout.files {
            try write(line(of: 105), to: "\(layout.workspace)/\(file)", in: base)
        }
        for (path, destination) in layout.links {
            let link = base.appending(path: layout.workspace + "/" + path)
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
        }
        try write("line_length: 99\n" + layout.config, to: layout.workspace + "/.swiftlint.yml", in: base)
        for (path, text) in layout.configs {
            try write(text, to: path, in: base)
        }
        return base.appending(path: layout.workspace, directoryHint: .isDirectory)
    }

    private func line(of length: Int) -> String {
        "// " + String(repeating: "x", count: length - 3) + "\n"
    }

    /// Writes `content` at `path` in `base`, in folders spelled as `path` has them.
    private func write(_ content: String, to path: String, in base: URL) throws {
        let folder = path.split(separator: "/").dropLast().joined(separator: "/")
        try StoredSpelling.makeFolder(at: folder, in: base.path)
        try content.write(to: base.appending(path: path), atomically: true, encoding: .utf8)
    }

    /// `files`, each relative to the workspace or absolute, by their paths in it, or else in `base`.
    private func relative(_ files: [String], to workspace: URL, in base: URL) -> [String] {
        let paths = files.map { file in
            let holder = [workspace.path, base.path].first { file.hasPrefix($0 + "/") }
            return holder.map { String(file.dropFirst($0.count + 1)) } ?? file
        }
        return paths.sorted()
    }
}
