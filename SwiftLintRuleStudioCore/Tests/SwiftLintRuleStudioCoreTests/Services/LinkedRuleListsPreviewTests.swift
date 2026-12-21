//
//  LinkedRuleListsPreviewTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Version History, Import Config and Compare Configs count the rules that a `parent_config` or
//  `child_config` turns on or off, as the save preview does (issue #215).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct LinkedRuleListsPreviewTests {
    private struct Fetcher: URLConfigFetcherProtocol {
        let yaml: String

        func fetchConfig(from _: URL) throws -> String { yaml }
        func validateURL(_: URL) -> URLValidationResult { .valid }
    }

    private static let rules = [
        Rule(id: "identifier_name", name: "Identifier Name", description: "", category: .style, isOptIn: false),
        Rule(id: "empty_count", name: "Empty Count", description: "", category: .performance, isOptIn: true),
    ]
    private static let team = "disabled_rules: [identifier_name]\nopt_in_rules: [empty_count]\n"
    private static let own = "parent_config: ../team.yml\n"
    /// What the app writes to turn both rules the other way.
    private static let overriding = own + "opt_in_rules:\n  - identifier_name\ndisabled_rules:\n  - empty_count\n"
    private static let bothSwitched = ConfigChangeSummary(turnedOn: ["identifier_name"], turnedOff: ["empty_count"])

    /// A folder holding `files`, keyed by their path in it.
    private static func withFolder(
        _ files: [String: String],
        run body: (URL) async throws -> Void
    ) async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedRuleListsPreviewTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (path, text) in files {
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        try await body(folder)
    }

    @Test("Version History shows what overriding a parent config changed, though the versions are kept elsewhere")
    func versionHistory() async throws {
        try await Self.withFolder([
            "team.yml": Self.team, "App/.swiftlint.yml": Self.overriding,
            "Backups/before": Self.own, "Backups/after": Self.overriding,
        ]) { folder in
            @MainActor
            func version(_ name: String) -> ConfigBackup {
                let path = folder.appendingPathComponent("Backups/\(name)")
                return ConfigBackup(id: name, path: path, timestamp: .distantPast, fileSize: 0)
            }
            let diff = try ConfigVersionHistoryService().diffBetween(
                version("before"),
                version("after"),
                of: folder.appendingPathComponent("App/.swiftlint.yml")
            )
            #expect(diff.knowing(Self.rules).changes == Self.bothSwitched)
        }
    }

    @Test("The import preview shows what a merge changes beneath a parent config")
    func mergeImport() async throws {
        try await Self.withFolder(["team.yml": Self.team, "App/.swiftlint.yml": Self.own]) { folder in
            let imported = "opt_in_rules: [identifier_name]\ndisabled_rules: [empty_count]\n"
            let preview = try await ConfigImportService(fetcher: Fetcher(yaml: imported)).fetchAndPreview(
                from: folder,
                currentConfigPath: folder.appendingPathComponent("App/.swiftlint.yml")
            )
            #expect(preview.diffs[.merge]?.knowing(Self.rules).changes == Self.bothSwitched)
        }
    }

    /// The replacement drops `parent_config`, and with it what the parent says.
    @Test("The import preview shows what replacing the file changes when it no longer pulls in its parent")
    func replacingImport() async throws {
        try await Self.withFolder(["team.yml": Self.team, "App/.swiftlint.yml": Self.own]) { folder in
            let imported = "disabled_rules: [todo]\n"
            let preview = try await ConfigImportService(fetcher: Fetcher(yaml: imported)).fetchAndPreview(
                from: folder,
                currentConfigPath: folder.appendingPathComponent("App/.swiftlint.yml")
            )
            let changes = try #require(preview.diffs[.replace]?.knowing(Self.rules).changes)
            #expect(changes.turnedOn == ["identifier_name"])
            #expect(changes.turnedOff == ["empty_count", "todo"])
        }
    }

    @Test("Compare Configs shows a rule that one project turns on over the parent they share")
    func compare() async throws {
        try await Self.withFolder([
            "team.yml": Self.team, "First/.swiftlint.yml": Self.own, "Second/.swiftlint.yml": Self.overriding,
        ]) { folder in
            let result = try ConfigComparisonService().compare(
                config1: folder.appendingPathComponent("First/.swiftlint.yml"),
                label1: "First",
                config2: folder.appendingPathComponent("Second/.swiftlint.yml"),
                label2: "Second",
                knownRules: Self.rules
            )
            #expect(result.onlyInFirst == ["empty_count"])
            #expect(result.onlyInSecond == ["identifier_name"])
            #expect(result.inBothSame.isEmpty)
        }
    }

    @Test("A copy of a config is compared with the configs the original pulls in")
    func compareCopy() async throws {
        try await Self.withFolder([
            "team.yml": Self.team, "App/.swiftlint.yml": Self.own, "Somewhere/Else/copy.yml": Self.overriding,
        ]) { folder in
            let original = folder.appendingPathComponent("App/.swiftlint.yml")
            let copy = folder.appendingPathComponent("Somewhere/Else/copy.yml")
            let result = try ConfigComparisonService().compare(
                ComparedConfig(file: original, label: "Current"),
                with: ComparedConfig(file: copy, label: "main", path: original),
                knownRules: Self.rules
            )
            #expect(result.onlyInFirst == ["empty_count"])
            #expect(result.onlyInSecond == ["identifier_name"])
        }
    }
}
