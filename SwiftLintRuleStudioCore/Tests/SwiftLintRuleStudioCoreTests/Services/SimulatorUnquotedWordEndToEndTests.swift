//
//  SimulatorUnquotedWordEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A list with an unquoted word in it that YAML has a type for, such as `yes` or `0x10`, and SwiftLint reads as
//  text (#275). The simulation took the list for empty, and its copy of the workspace lacked what links lead to.
//  Each config is linted by the real swiftlint binary where it is and in the simulation's copy.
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
struct SimulatorUnquotedWordEndToEndTests {
    nonisolated static let own = "top/ws/A.swift"
    nonisolated static let generated = "top/ws/Gen/G.swift"
    nonisolated static let kit = "kit/K.swift"

    @Test("an excluded list with such a word in it is the whole list, so links to folders are followed",
          arguments: ["yes", "no", "on", "off", "0x10", "1_000", "1:30"])
    func excluded(word: String) async throws {
        try await expectAgreement(on: [Self.kit, Self.own], config: "excluded: [\(word), Gen]\n")
    }

    @Test("a list with a number in it is still no list")
    func number() async throws {
        try await expectAgreement(on: [Self.generated, Self.own], config: "excluded: [2024, Gen]\n")
    }

    @Test("an included list with such a word in it reaches a folder beside the workspace")
    func included() async throws {
        try await expectAgreement(on: [Self.kit, Self.own], config: "included: [no, A.swift, ../../kit]\n")
    }

    @Test("a parent config with such a name is pulled in")
    func parentConfig() async throws {
        try await expectAgreement(
            on: [Self.kit, Self.own],
            config: "parent_config: on\n",
            others: ["on": "excluded: [Gen]\n"]
        )
    }

    /// As in ``SimulatorPrivateExclusionTests``: SwiftLint matches nothing with the pattern.
    @Test("a pattern with /private in front beside such a word is read as SwiftLint reads it")
    func privatePattern() async throws {
        try await expectAgreement(
            on: [Self.generated, Self.kit, Self.own],
            config: "excluded: [yes, \"/private<base>/top/ws/G*\"]\n",
            in: FileManager.default.temporaryDirectory
        )
    }

    // MARK: - Helpers

    /// Has SwiftLint lint `<base>/top/ws` with `config`, `<base>` standing for a new folder in `holder`, and
    /// simulates it. The workspace has a file of its own, one in `Gen`, and a link to `<base>/kit`.
    private func expectAgreement(
        on reported: [String],
        config: String,
        others: [String: String] = [:],
        in holder: URL = .cachesDirectory
    ) async throws {
        let base = holder.appending(path: "UnquotedWordTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        for file in [Self.own, Self.generated, Self.kit] {
            try write("let a = 1\n", to: base.appending(path: file))
        }
        for (name, text) in others.merging([".swiftlint.yml": config], uniquingKeysWith: { $1 }) {
            try write(text.replacingOccurrences(of: "<base>", with: base.path), to: workspace.appending(path: name))
        }
        let link = workspace.appending(path: "L")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "../../kit")

        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)
        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let violations = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = violations.filter { $0["rule_id"] as? String == "identifier_name" }
            .compactMap { $0["file"] as? String }
        #expect(relative(files, workspace: workspace, base: base) == reported.sorted())

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "identifier_name",
            workspace: Workspace(path: workspace),
            baseConfigPath: nil,
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(relative(Array(result.affectedFiles), workspace: workspace, base: base) == reported.sorted())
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
