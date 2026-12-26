//
//  WorkspaceManagerConfigTests.swift
//  SwiftLintRuleStudioTests
//
//  Config file tests for WorkspaceManager
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct WorkspaceManagerConfigTests {
    @Test("WorkspaceManager checkConfigFileExists clears missing state without workspace")
    func testCheckConfigFileExistsWithoutWorkspace() async throws {
        let isMissing = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            manager.configFileMissing = true
            manager.checkConfigFileExists()
            return manager.configFileMissing
        }

        #expect(isMissing == false)
    }

    @Test("WorkspaceManager detects missing config file")
    func testDetectMissingConfigFile() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let isMissing = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            manager.checkConfigFileExists()
            return manager.configFileMissing
        }

        #expect(isMissing)
    }

    @Test("WorkspaceManager detects existing config file")
    func testDetectExistingConfigFile() async throws {
        let workspace = try WorkspaceTestHelpers.createWorkspaceWithConfig()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let isMissing = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            manager.checkConfigFileExists()
            return manager.configFileMissing
        }

        #expect(isMissing == false)
    }

    @Test("WorkspaceManager flags a config SwiftLint rejects for only_rules beside opt_in_rules")
    func testCheckConfigRuleListsFlagsConflict() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        let configPath = workspace.appendingPathComponent(".swiftlint.yml")

        let problems = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            var problems: [ConfigRuleListsProblem?] = []
            for content in [
                "only_rules:\n  - force_cast\nopt_in_rules:\n  - empty_count\n",
                "only_rules:\n  - force_cast\n  - unused_import\nanalyzer_rules:\n  - unused_import\n",
                "only_rules:\n  - force_cast\n",
            ] {
                try content.write(to: configPath, atomically: true, encoding: .utf8)
                manager.checkConfigRuleLists()
                problems.append(manager.configRuleListsProblem)
            }
            try FileManager.default.removeItem(at: configPath)
            manager.checkConfigRuleLists()
            problems.append(manager.configRuleListsProblem)
            return problems
        }

        #expect(problems == [.onlyRulesConflict, .analyzerRulesInOnlyRules(["unused_import"]), nil, nil])
    }

    @Test("WorkspaceManager says why SwiftLint ignores the config, until that is fixed")
    func testCheckConfigRuleListsFindsIgnoredConfig() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        func write(_ content: String, to name: String) throws {
            try content.write(to: workspace.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        try write("parent_config: base.yml\nchild_config: strict.yml\n", to: ".swiftlint.yml")

        let problems = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            var problems: [RootConfigurationProblem?] = []
            for (base, strict) in [("a: [", "a: ["), ("a: [", ""), ("child_config: a.yml", ""), ("", "")] {
                try write(base, to: "base.yml")
                try write(strict, to: "strict.yml")
                manager.checkConfigRuleLists()
                problems.append(manager.ignoredConfigProblem)
            }
            try write("parent_config: [", to: ".swiftlint.yml")
            manager.checkConfigRuleLists()
            problems.append(manager.ignoredConfigProblem)
            return problems
        }

        #expect(problems.map { $0?.explanation } == [
            "base.yml and strict.yml can't be opened, or aren't valid YAML.",
            "base.yml can't be opened, or isn't valid YAML.",
            "base.yml has more than one child, .swiftlint.yml and a.yml, counting each config that names it in "
                + "`parent_config`. SwiftLint allows one.",
            nil,
            nil,
        ])
    }

    @Test("With clashing lists in the config itself, a reason that holds on some runs only isn't given")
    func testClashingListsHideReasonOfSomeRuns() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        func write(_ content: String, to name: String) throws {
            try content.write(to: workspace.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        try FileManager.default.createDirectory(
            at: workspace.appendingPathComponent("shared"), withIntermediateDirectories: true
        )
        try write("child_config: two.yml\n", to: "shared/one.yml")
        try write("child_config: three.yml\n", to: "shared/two.yml")
        try write("parent_config: two.yml\n", to: "shared/three.yml")
        let config = "child_config: shared/one.yml\n"

        try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try write(config, to: ".swiftlint.yml")
            try manager.openWorkspace(at: workspace)
            manager.checkConfigRuleLists()
            #expect(manager.ignoredConfigProblem?.dropsOnEveryRun == false)

            // The SwiftLint built into the app uses them every time (#356).
            manager.mutualReferences = .usedOnEveryRun
            manager.checkConfigRuleLists()
            #expect(manager.ignoredConfigProblem == nil)
            manager.mutualReferences = .usedOnSomeRuns

            try write(config + "only_rules: [todo]\ndisabled_rules: [todo]\n", to: ".swiftlint.yml")
            manager.checkConfigRuleLists()
            #expect(manager.configRuleListsProblem == .onlyRulesConflict)
            #expect(manager.ignoredConfigProblem == nil)
        }
    }

    @Test("where SwiftLint applies the file by itself, its own custom rules' names count, not those it pulls in")
    func testCustomRulesOfConfigAppliedAlone() async throws {
        let files = [
            "File.swift": "",
            ".swiftlint.yml": "parent_config: base.yml\nchild_config: last.yml\n"
                + "custom_rules: {force_cast: {regex: as}}\n",
            "base.yml": "a: [\n",
            "last.yml": "custom_rules: {force_try: {regex: try}}\n",
        ]
        // It does under /private, as the temporary folder is, and through a symlink.
        let link = URL.cachesDirectory.appendingPathComponent("AppliedAloneLink-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: .cachesDirectory)
        defer { try? FileManager.default.removeItem(at: link) }
        let places = [
            (FileManager.default.temporaryDirectory, ["force_cast"]), (link, ["force_cast"]), (.cachesDirectory, []),
        ]
        for (place, expected) in places {
            let workspace = place.appendingPathComponent("AppliedAlone-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: workspace) }
            for (name, content) in files {
                try content.write(to: workspace.appendingPathComponent(name), atomically: true, encoding: .utf8)
            }
            let names = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
                try manager.openWorkspace(at: workspace)
                manager.checkConfigRuleLists()
                return manager.configCustomRuleIds
            }
            #expect(names == Set(expected))
        }
    }

    @Test("nor do those it pulls in where SwiftLint couldn't fetch a remote config")
    func testCustomRulesWithoutRemoteConfig() async throws {
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppliedAlone-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        for (name, content) in [
            "File.swift": "",
            ".swiftlint.yml": "parent_config: https://example.com/base.yml\nchild_config: last.yml\n"
                + "custom_rules: {force_cast: {regex: as}}\n",
            "last.yml": "custom_rules: {force_try: {regex: try}}\n",
        ] {
            try content.write(to: workspace.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let names = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            let fetches = manager.remoteConfigFetches
            fetches.finished(fetches.lintStarts(in: workspace))
            manager.checkConfigRuleLists()
            return manager.configCustomRuleIds
        }
        #expect(names == ["force_cast"])
    }

    @Test("WorkspaceManager creates default config file")
    func testCreateDefaultConfigFile() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let (configPath, exists) = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            let configPath = try manager.createDefaultConfigFile()
            let exists = configPath.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            return (configPath, exists)
        }

        #expect(configPath != nil)
        #expect(exists)
    }

    @Test("Default config excludes build dirs at any depth via ** globs")
    func testDefaultConfigGlobsNestedBuildDirs() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let content = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            let configPath = try manager.createDefaultConfigFile()
            return try String(contentsOf: #require(configPath), encoding: .utf8)
        }

        // Nestable build/metadata dirs use a quoted ** glob so they match nested
        // SPM packages (e.g. Core/.build), not just the workspace-root dir.
        #expect(content.contains("\"**/.build\""))
        #expect(content.contains("\"**/.swiftpm\""))
        #expect(content.contains("\"**/xcuserdata\""))
        // A bare top-level-only entry must NOT be present for .build.
        #expect(content.contains("- .build\n") == false)
    }

    @Test("WorkspaceManager does not overwrite existing config file")
    func testDoesNotOverwriteConfigFile() async throws {
        let workspace = try WorkspaceTestHelpers.createWorkspaceWithConfig()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let originalContent = try String(
            contentsOf: workspace.appendingPathComponent(".swiftlint.yml"),
            encoding: .utf8
        )

        let savedContent = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            _ = try manager.createDefaultConfigFile()
            return try String(
                contentsOf: workspace.appendingPathComponent(".swiftlint.yml"),
                encoding: .utf8
            )
        }

        #expect(savedContent == originalContent)
    }

    @Test("WorkspaceManager updates configFileMissing when workspace closes")
    func testConfigFileMissingOnClose() async throws {
        let workspace = try WorkspaceTestHelpers.createWorkspaceWithConfig()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let isMissing = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            manager.closeWorkspace()
            return manager.configFileMissing
        }

        #expect(isMissing == false)
    }

    @Test("WorkspaceManager checks config file on workspace change")
    func testCheckConfigFileOnWorkspaceChange() async throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }

        let isMissing = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: workspace)
            manager.checkConfigFileExists()
            return manager.configFileMissing
        }

        #expect(isMissing)
    }
}
