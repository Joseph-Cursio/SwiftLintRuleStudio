import Foundation
import SwiftLintFramework
@testable import SwiftLintInProcessBackend
import Testing

/// Nested configs are checked, then handed to SwiftLint as they were when checked, so a save that
/// lands between the two can't end the app (#177).
struct NestedConfigurationsTests {
    private static let source = "let values: [Int] = []\nlet isEmpty = values.count == 0\n"
    private static let optIn = "opt_in_rules:\n  - empty_count\n"

    private func makeWorkspace(_ files: [String: String]) throws -> URL {
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("NestedConfigurationsTests-\(UUID().uuidString)", isDirectory: true)
        for (path, text) in files {
            try write(text, to: path, in: workspace)
        }
        return workspace
    }

    private func write(_ text: String, to path: String, in workspace: URL) throws {
        let file = workspace.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// The configuration of each file by name, as a lint of `workspace` builds them, with
    /// `afterCheck` run between the check of the nested configs and SwiftLint's reading of them.
    private func configurations(
        in workspace: URL,
        afterCheck: () throws -> Void = {}
    ) throws -> [String: Configuration] {
        SwiftLintInProcessActor.prepare()
        return try CurrentWorkingDirectory.$url.withValue(workspace) {
            let (root, fileGraph) = try SwiftLintInProcessActor.withConfigurationCaches {
                try InProcessConfiguration.root(configPath: nil, workspacePath: workspace)
            }
            let files = root.lintableFiles(inPath: workspace, forceExclude: false, excludeByPrefix: false)
            let nested = try NestedConfigurations(for: files, root: root, fileGraph: fileGraph)
            try afterCheck()
            let configurations = try SwiftLintInProcessActor.withConfigurationCaches {
                try nested.configurations(for: files)
            }
            let names = files.map { $0.path?.lastPathComponent ?? "" }
            return Dictionary(uniqueKeysWithValues: zip(names, configurations))
        }
    }

    private func runsEmptyCount(_ configuration: Configuration?) -> Bool {
        configuration?.rules.contains { type(of: $0).identifier == "empty_count" } == true
    }

    @Test("A nested config rewritten once it is checked applies as it was", arguments: [
        "disabled_rules: [\n", "swiftlint_version: 0.0.1\n", "? [a, b]\n: c\n", "disabled_rules:\n  - empty_count\n",
    ])
    func rewrittenAfterTheCheck(rewritten: String) throws {
        let workspace = try makeWorkspace([
            "Root.swift": Self.source,
            "Nested/.swiftlint.yml": Self.optIn,
            "Nested/Deep/Inner.swift": Self.source,
        ])
        defer { try? FileManager.default.removeItem(at: workspace) }

        let configurations = try configurations(in: workspace) {
            try write(rewritten, to: "Nested/.swiftlint.yml", in: workspace)
        }

        #expect(runsEmptyCount(configurations["Inner.swift"]))
        #expect(!runsEmptyCount(configurations["Root.swift"]))
    }

    @Test("Each file gets its nearest nested config, merged onto the root's")
    func nearestConfigApplies() throws {
        let workspace = try makeWorkspace([
            ".swiftlint.yml": Self.optIn + "disabled_rules:\n  - todo\n",
            "Root.swift": Self.source,
            "Off/.swiftlint.yml": "disabled_rules:\n  - empty_count\n",
            "Off/Off.swift": Self.source,
            "Off/On/.swiftlint.yml": Self.optIn,
            "Off/On/Deep/On.swift": Self.source,
            "Plain/Plain.swift": Self.source,
        ])
        defer { try? FileManager.default.removeItem(at: workspace) }

        let configurations = try configurations(in: workspace)

        let counting = configurations.filter { runsEmptyCount($0.value) }.keys.sorted()
        #expect(counting == ["On.swift", "Plain.swift", "Root.swift"])
        #expect(configurations.values.allSatisfy { configuration in
            !configuration.rules.contains { type(of: $0).identifier == "todo" }
        })
    }

    /// SwiftLint can't use a root and a `child_config` that name each other, and starts from its
    /// defaults. Its search then no longer passes over the child as part of the root.
    @Test("A config of a chain SwiftLint can't build applies to the files beside it")
    func brokenChain() throws {
        let workspace = try makeWorkspace([
            ".swiftlint.yml": "child_config: Nested/.swiftlint.yml\n",
            "Root.swift": Self.source,
            "Nested/.swiftlint.yml": "child_config: ../.swiftlint.yml\n" + Self.optIn,
            "Nested/Inner.swift": Self.source,
        ])
        defer { try? FileManager.default.removeItem(at: workspace) }

        let configurations = try configurations(in: workspace)

        #expect(runsEmptyCount(configurations["Inner.swift"]))
        #expect(!runsEmptyCount(configurations["Root.swift"]))
        let ruleIds = try SwiftLintConfigurationProbe.enabledRuleIds(for: "Inner.swift", in: workspace)
        #expect(ruleIds.contains("empty_count"))
    }
}
