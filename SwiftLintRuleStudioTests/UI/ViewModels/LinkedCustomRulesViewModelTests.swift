//
//  LinkedCustomRulesViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Version Check, the Migration Assistant and the Dashboard each load the workspace's
//  config, and have to know the custom rules of the configs it pulls in.
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

private final class StubVersionCLI: SwiftLintCLIProtocol, Sendable {
    func getVersion() -> String { "0.65.1" }
    func detectSwiftLintPath() -> URL { URL(fileURLWithPath: "/usr/bin/swiftlint") }
    func executeRulesCommand() -> Data { Data() }
    func executeRuleDetailCommand(ruleId _: String) -> Data { Data() }
    func generateDocsForRule(ruleId _: String) -> String { "" }
    func executeLintCommand(configPath _: URL?, workspacePath _: URL) -> Data { Data() }
}

@MainActor
struct LinkedCustomRulesViewModelTests {
    /// A workspace whose parent config defines a custom rule with the name of a rule SwiftLint removed, which
    /// the workspace's own file turns off. The file also names `inert_defer`, which SwiftLint removed too.
    private func makeWorkspace() throws -> Workspace {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedCustomRulesViewModelTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "custom_rules:\n  valid_docs:\n    regex: \"TODO\"\n"
            .write(to: folder.appendingPathComponent("base.yml"), atomically: true, encoding: .utf8)
        try "parent_config: base.yml\ndisabled_rules:\n  - valid_docs\n  - inert_defer\n"
            .write(to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        return Workspace(path: folder)
    }

    @Test("Version Check doesn't list the parent's custom rule")
    func versionCheck() async throws {
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace.path) }
        let viewModel = VersionCompatibilityViewModel(
            checker: VersionCompatibilityChecker(),
            swiftLintCLI: StubVersionCLI(),
            configPath: workspace.configPath
        )
        viewModel.checkCompatibility()
        await viewModel.checkTask?.value
        #expect(viewModel.report?.removedRules.map(\.ruleId) == ["inert_defer"])
    }

    @Test("The migration plan doesn't name the parent's custom rule")
    func migrationPlan() async throws {
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace.path) }
        let viewModel = MigrationAssistantViewModel(
            assistant: MigrationAssistant(),
            swiftLintCLI: StubVersionCLI(),
            configPath: workspace.configPath
        )
        viewModel.previousVersion = "0.65.0"
        viewModel.detectMigrations()
        await viewModel.detectTask?.value
        #expect(viewModel.migrationPlan?.autoApplyableSteps.map(\.id) == ["remove-inert_defer"])
    }

    @Test("The migration, its preview and the saved file leave the parent's custom rule off")
    func migration() async throws {
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace.path) }
        let configPath = try #require(workspace.configPath)
        // The settings key makes the plan name the rule, so applying it has to tell the key from the list entry.
        let text = try String(contentsOf: configPath, encoding: .utf8)
        try (text + "valid_docs: error\n").write(to: configPath, atomically: true, encoding: .utf8)

        let viewModel = MigrationAssistantViewModel(
            assistant: MigrationAssistant(),
            swiftLintCLI: StubVersionCLI(),
            configPath: configPath
        )
        viewModel.previousVersion = "0.65.0"
        viewModel.detectMigrations()
        await viewModel.detectTask?.value
        #expect(viewModel.migrationPlan?.autoApplyableSteps.map(\.id) == ["remove-inert_defer", "remove-valid_docs"])

        viewModel.previewChanges()
        let preview = try #require(viewModel.previewDiff)
        #expect(try YAMLConfigurationEngine.parse(preview.after).disabledRules == ["valid_docs"])

        viewModel.applyMigration()
        #expect(viewModel.error == nil)
        let saved = try YAMLConfigurationEngine.loadConfig(at: configPath)
        #expect(saved.disabledRules == ["valid_docs"])
        #expect(saved.builtInRuleIdsAsWritten == ["valid_docs"], "only the list entry is left")
        #expect(saved.passthroughNodes["valid_docs"] == nil)
    }

    @Test("The Dashboard's health score doesn't count the parent's custom rule")
    func dashboard() async throws {
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace.path) }
        let viewModel = DashboardViewModel(
            analyzer: ConfigurationHealthAnalyzer(),
            violationStorage: try ViolationStorageActor(useInMemory: true)
        ) { YAMLConfigurationEngine(configPath: $0) }
        await viewModel.load(rules: [], workspace: workspace)
        #expect(viewModel.report?.breakdown.noDeprecatedRules == 75, "inert_defer alone")
    }
}
