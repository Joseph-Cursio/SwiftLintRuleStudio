//
//  ImpactSimulatorLetterCaseEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  SwiftLint ignores case in `excluded` even where the disk tells `lib` from `LIB`, so one entry may
//  exclude two folders (#231). Each layout is on a real case-sensitive volume, and linted by the real
//  swiftlint binary there and in the simulation's copy.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

// @MainActor for the reason ImpactSimulatorShadowEndToEndTests gives.
@MainActor
struct ImpactSimulatorLetterCaseEndToEndTests {

    /// `<base>/top/ws` with its configs, and what SwiftLint finds `line_length` broken in there.
    nonisolated struct Layout: Sendable {
        let config: String
        /// `more.yml`, for the configs that pull it in.
        var more = ""
        /// Where the link to a folder in `TOP` leads.
        var upperLink = "../../TOP/ws"
        let violations: [String]
    }

    /// Every file of a layout: `lib`, `LIB` and those in `TOP` are reached by links in the workspace.
    nonisolated static let all = [
        "../../LIB/C.swift", "../../TOP/ws/Gen/T.swift", "../../lib/B.swift", "A.swift", "Gen/G.swift",
    ]
    nonisolated static let withoutLibs = ["../../TOP/ws/Gen/T.swift", "A.swift", "Gen/G.swift"]
    nonisolated static let withoutGens = ["../../LIB/C.swift", "../../lib/B.swift", "A.swift"]

    nonisolated static let layouts = [
        // Excluding something is what has SwiftLint follow the links.
        Layout(config: "excluded: [none]\n", violations: all),
        Layout(config: "excluded: [../../lib]\n", violations: withoutLibs),
        Layout(config: "excluded: [../../LIB/]\n", violations: withoutLibs),
        Layout(config: "excluded: [../../Lib]\n", violations: withoutLibs),
        Layout(config: "excluded: [\"<base>/lib/*.swift\"]\n", violations: withoutLibs),
        Layout(config: "excluded: [../../lib/B.swift]\n", violations: all.filter { !$0.hasSuffix("B.swift") }),
        Layout(config: "parent_config: more.yml\n", more: "excluded: [../../lib]\n", violations: withoutLibs),
        // `top/ws/Gen` and `TOP/ws/Gen`.
        Layout(config: "excluded: [Gen]\n", violations: withoutGens),
        Layout(config: "excluded: [\"${PWD}/Gen\"]\n", violations: withoutGens),
        Layout(config: "excluded: [\"<base>/TOP/ws/Gen\"]\n", violations: withoutGens),
        // Patterns starting above `TOP/ws/Gen`, which take nothing there, or all.
        Layout(config: "excluded: [\"**/None\"]\n", upperLink: "../../TOP/ws/Gen", violations: all),
        Layout(config: "excluded: [\"G*n\"]\n", upperLink: "../../TOP/ws/Gen", violations: withoutGens),
        // An inclusion of `Gen` cancels its exclusion, in both.
        Layout(
            config: "included: [., Gen]\nexcluded: [none]\nparent_config: more.yml\n",
            more: "excluded: [Gen]\n",
            violations: all
        ),
    ]

    @Test("an exclusion takes every linked folder it matches ignoring case, on a volume that minds case")
    func excludesFoldersInBothCases() async throws {
        let isAvailable = ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint"]
            .contains { FileManager.default.fileExists(atPath: $0) }
        guard isAvailable else { return }
        let volume = try CaseSensitiveVolume()
        defer { volume.remove() }
        for (index, layout) in Self.layouts.enumerated() {
            let base = volume.root.appending(path: "\(index)", directoryHint: .isDirectory)
            let workspace = try makeWorkspace(layout, in: base)
            let cli = SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: volume.root))
            let comment = Comment(rawValue: layout.config + layout.more)

            let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
            let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
            let files = reported.filter { $0["rule_id"] as? String == "line_length" }
                .compactMap { $0["file"] as? String }
            #expect(relative(files, to: workspace) == layout.violations, comment)

            let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
                ruleId: "line_length",
                workspace: Workspace(path: workspace),
                baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
                options: RuleSimulationOptions(isOptIn: false)
            )
            #expect(result.isMeasured, comment)
            #expect(relative(Array(result.affectedFiles), to: workspace) == layout.violations, comment)
        }
    }

    private func makeWorkspace(_ layout: Layout, in base: URL) throws -> URL {
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        for source in Self.all {
            try write(long, to: workspace.appending(path: source).standardizedFileURL)
        }
        for (name, text) in [(".swiftlint.yml", "line_length: 40\n" + layout.config), ("more.yml", layout.more)] {
            try write(text.replacingOccurrences(of: "<base>", with: base.path), to: workspace.appending(path: name))
        }
        for (link, destination) in [("one", "../../lib"), ("two", "../../LIB"), ("three", layout.upperLink)] {
            let path = workspace.appending(path: link).path
            try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: destination)
        }
        return workspace
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `files`, each relative to the workspace or absolute, by their paths from it.
    private func relative(_ files: [String], to workspace: URL) -> [String] {
        files.map { file in
            file.hasPrefix("/") ? ConfigTreeDiscovery.path(of: URL(fileURLWithPath: file), from: workspace) : file
        }
        .sorted()
    }
}
