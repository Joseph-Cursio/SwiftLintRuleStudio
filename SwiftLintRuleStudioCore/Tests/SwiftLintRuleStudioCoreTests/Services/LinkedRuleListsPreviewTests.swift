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

    @Test("Compare Configs shows that a custom rule two parents define differs, though neither project has it")
    func customRuleRedefined() async throws {
        func parent(_ regex: String) -> String { "custom_rules:\n  no_dump:\n    regex: '\(regex)'\n" }
        try await Self.withFolder([
            "One/team.yml": parent("dump"), "One/App/.swiftlint.yml": Self.own,
            "Two/team.yml": parent("dump\\("), "Two/App/.swiftlint.yml": Self.own,
        ]) { folder in
            @MainActor
            func compare(_ other: String) throws -> ConfigComparisonResult {
                try ConfigComparisonService().compare(
                    config1: folder.appendingPathComponent("One/App/.swiftlint.yml"),
                    label1: "One",
                    config2: folder.appendingPathComponent("\(other)/App/.swiftlint.yml"),
                    label2: other,
                    knownRules: Self.rules
                )
            }
            let two = try compare("Two")
            #expect(two.otherDifferences == ["custom_rules changed"])
            #expect(two.totalDifferences == 1)
            let one = try compare("One")
            #expect(one.totalDifferences == 0)
        }
    }

    @Test("Moving settings into a parent changes nothing", arguments: [
        "custom_rules:\n  no_dump:\n    regex: 'dump'\n",
        "swiftlint_version: 0.65.1\n",
        "excluded:\n  - Pods/\n",
        "line_length: [120, 200]\n",
    ])
    func movedToParent(settings: String) async throws {
        try await Self.withFolder([
            "One/App/.swiftlint.yml": settings,
            "Two/App/team.yml": settings, "Two/App/.swiftlint.yml": "parent_config: team.yml\n",
        ]) { folder in
            let result = try ConfigComparisonService().compare(
                config1: folder.appendingPathComponent("One/App/.swiftlint.yml"),
                label1: "One",
                config2: folder.appendingPathComponent("Two/App/.swiftlint.yml"),
                label2: "Two",
                knownRules: Self.rules
            )
            #expect(result.otherDifferences == ["parent_config added"])
            #expect(result.totalDifferences == 1)
        }
    }

    @Test("Compare Configs shows the SwiftLint versions that a file and its parent ask for")
    func versionInParent() async throws {
        try await Self.withFolder([
            "One/.swiftlint.yml": "parent_config: team.yml\nswiftlint_version: 0.65.1\n", "One/team.yml": "",
            "Two/.swiftlint.yml": "parent_config: team.yml\nswiftlint_version: 0.65.1\n",
            "Two/team.yml": "swiftlint_version: 0.64.0\n",
        ]) { folder in
            let result = try ConfigComparisonService().compare(
                config1: folder.appendingPathComponent("One/.swiftlint.yml"),
                label1: "One",
                config2: folder.appendingPathComponent("Two/.swiftlint.yml"),
                label2: "Two",
                knownRules: Self.rules
            )
            #expect(result.otherDifferences == ["swiftlint_version: 0.65.1 → 0.64.0, 0.65.1"])
        }
    }

    @Test("A repair says that the parent's custom rules start to run", arguments: [true, false])
    func ignoredFile(isRepaired: Bool) async throws {
        let parent = "custom_rules:\n  no_dump:\n    regex: 'dump'\n"
        let ignored = Self.own + "only_rules: [force_cast]\nopt_in_rules: [empty_count]\n"
        let mended = Self.own + "opt_in_rules: [empty_count]\n"
        try await Self.withFolder([
            "team.yml": parent,
            "One/.swiftlint.yml": isRepaired ? ignored : mended,
            "Two/.swiftlint.yml": isRepaired ? mended : ignored,
        ]) { folder in
            let result = try ConfigComparisonService().compare(
                config1: folder.appendingPathComponent("One/.swiftlint.yml"),
                label1: "One",
                config2: folder.appendingPathComponent("Two/.swiftlint.yml"),
                label2: "Two",
                knownRules: Self.rules
            )
            #expect(result.onlyInSecond.contains("no_dump") == isRepaired)
            #expect(result.onlyInFirst.contains("no_dump") == !isRepaired)
            #expect(!result.otherDifferences.contains { $0.hasPrefix("custom_rules") })
        }
    }
}
