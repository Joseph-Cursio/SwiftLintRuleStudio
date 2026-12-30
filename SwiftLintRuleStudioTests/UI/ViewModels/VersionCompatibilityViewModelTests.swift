//
//  VersionCompatibilityViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for VersionCompatibilityViewModel state management and service delegation
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
private final class SpyCompatibilityChecker: VersionCompatibilityCheckerProtocol, @unchecked Sendable {
    private let reportToReturn: CompatibilityReport

    var checkCallCount = 0
    var lastCheckedVersion: String?

    init(reportToReturn: CompatibilityReport = CompatibilityReport(
        swiftLintVersion: "0.57.0",
        deprecatedRules: [],
        removedRules: [],
        renamedRules: [],
        availableNewRules: []
    )) {
        self.reportToReturn = reportToReturn
    }

    func checkCompatibility(
        config _: YAMLConfigurationEngine.YAMLConfig,
        swiftLintVersion: String
    ) -> CompatibilityReport {
        checkCallCount += 1
        lastCheckedVersion = swiftLintVersion
        return reportToReturn
    }
}

private final class SpyCompatibilityCLI: SwiftLintCLIProtocol, @unchecked Sendable {
    private let versionToReturn: String
    private let shouldThrow: Bool

    init(versionToReturn: String = "0.57.0", shouldThrow: Bool = false) {
        self.versionToReturn = versionToReturn
        self.shouldThrow = shouldThrow
    }

    func getVersion() throws -> String {
        if shouldThrow {
            throw NSError(domain: "SpyCLI", code: 1, userInfo: [NSLocalizedDescriptionKey: "CLI unavailable"])
        }
        return versionToReturn
    }

    func detectSwiftLintPath() throws -> URL { URL(fileURLWithPath: "/usr/bin/swiftlint") }
    func executeRulesCommand() throws -> Data { Data() }
    func executeRuleDetailCommand(ruleId _: String) throws -> Data { Data() }
    func generateDocsForRule(ruleId _: String) throws -> String { "" }
    func executeLintCommand(configPath _: URL?, workspacePath _: URL) throws -> Data { Data() }
}

/// A CLI whose first `getVersion()` parks on a gate and returns `versions[0]`;
/// later calls return the corresponding later element immediately.
private final class GatedVersionCLI: SwiftLintCLIProtocol, @unchecked Sendable {
    private let gate: SupersededTaskGate
    private let versions: [String]

    init(gate: SupersededTaskGate, versions: [String]) {
        self.gate = gate
        self.versions = versions
    }

    func getVersion() async throws -> String {
        let index = await gate.arrive()
        return versions[min(index, versions.count - 1)]
    }

    func detectSwiftLintPath() throws -> URL { URL(fileURLWithPath: "/usr/bin/swiftlint") }
    func executeRulesCommand() throws -> Data { Data() }
    func executeRuleDetailCommand(ruleId _: String) throws -> Data { Data() }
    func generateDocsForRule(ruleId _: String) throws -> String { "" }
    func executeLintCommand(configPath _: URL?, workspacePath _: URL) throws -> Data { Data() }
}

@MainActor
struct VersionCompatibilityViewModelTests {

    // MARK: - Helpers

    private func makeTempConfigURL(yaml: String = "disabled_rules: []\n") throws -> (configPath: URL, tempDir: URL) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let configPath = tempDir.appendingPathComponent(".swiftlint.yml")
        try yaml.write(to: configPath, atomically: true, encoding: .utf8)
        return (configPath, tempDir)
    }

    private func makeReport(
        version: String = "0.57.0",
        renamed: [RenamedRuleInfo] = []
    ) -> CompatibilityReport {
        CompatibilityReport(
            swiftLintVersion: version,
            deprecatedRules: [],
            removedRules: [],
            renamedRules: renamed,
            availableNewRules: []
        )
    }

    // MARK: - Initial State

    @Test("Initial state has nil report, not checking, no error, no current version")
    func testInitialState() {
        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: nil
        )

        #expect(viewModel.report == nil)
        #expect(viewModel.isChecking == false)
        #expect(viewModel.error == nil)
        #expect(viewModel.currentVersion == nil)
    }

    // MARK: - checkCompatibility() guard path

    @Test("checkCompatibility with nil configPath sets YAMLConfigError synchronously")
    func testCheckCompatibilityNilConfigPathSetsError() {
        let checker = SpyCompatibilityChecker()
        let viewModel = VersionCompatibilityViewModel(
            checker: checker,
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: nil
        )

        viewModel.checkCompatibility()

        #expect(viewModel.error is YAMLConfigError)
        #expect(checker.checkCallCount == 0)
    }

    // MARK: - checkCompatibility() async Task path

    @Test("checkCompatibility stores error and clears isChecking when CLI throws")
    func testCheckCompatibilityCLIErrorSetsError() async throws {
        let cli = SpyCompatibilityCLI(shouldThrow: true)
        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: cli,
            configPath: URL(fileURLWithPath: "/tmp/.swiftlint.yml")
        )

        viewModel.checkCompatibility()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.error != nil)
        #expect(viewModel.isChecking == false)
        #expect(viewModel.report == nil)
    }

    @Test("checkCompatibility populates report from checker on success")
    func testCheckCompatibilityPopulatesReport() async throws {
        let (configPath, tempDir) = try makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let expectedReport = makeReport(version: "0.57.0")
        let checker = SpyCompatibilityChecker(reportToReturn: expectedReport)
        let cli = SpyCompatibilityCLI(versionToReturn: "0.57.0")
        let viewModel = VersionCompatibilityViewModel(
            checker: checker,
            swiftLintCLI: cli,
            configPath: configPath
        )

        viewModel.checkCompatibility()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(checker.checkCallCount == 1)
        #expect(viewModel.report?.swiftLintVersion == "0.57.0")
        #expect(viewModel.error == nil)
    }

    @Test("checkCompatibility sets currentVersion from CLI response")
    func testCheckCompatibilitySetsCurrentVersion() async throws {
        let (configPath, tempDir) = try makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cli = SpyCompatibilityCLI(versionToReturn: "0.57.0")
        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: cli,
            configPath: configPath
        )

        viewModel.checkCompatibility()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.currentVersion == "0.57.0")
    }

    @Test("checkCompatibility clears isChecking after task completes")
    func testCheckCompatibilityClearsIsChecking() async throws {
        let (configPath, tempDir) = try makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: configPath
        )

        viewModel.checkCompatibility()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.isChecking == false)
    }

    @Test("checkCompatibility passes parsed config to checker")
    func testCheckCompatibilityPassesConfigToChecker() async throws {
        let (configPath, tempDir) = try makeTempConfigURL(yaml: "disabled_rules:\n  - force_cast\n")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let checker = SpyCompatibilityChecker()
        let viewModel = VersionCompatibilityViewModel(
            checker: checker,
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: configPath
        )

        viewModel.checkCompatibility()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(checker.lastCheckedVersion == "0.57.0")
    }

    @Test("A superseded checkCompatibility does not overwrite the newer run's result")
    func testSupersededCheckDoesNotOverwrite() async throws {
        let (configPath, tempDir) = try makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let gate = SupersededTaskGate()
        let cli = GatedVersionCLI(gate: gate, versions: ["0.50.0", "0.57.0"])
        let checker = SpyCompatibilityChecker(reportToReturn: makeReport(version: "0.57.0"))
        let viewModel = VersionCompatibilityViewModel(checker: checker, swiftLintCLI: cli, configPath: configPath)

        viewModel.checkCompatibility()          // run 1 parks in getVersion (would yield 0.50.0)
        let staleTask = viewModel.checkTask
        await gate.awaitFirstEntered()
        viewModel.checkCompatibility()          // run 2 supersedes run 1 (yields 0.57.0)
        await viewModel.checkTask?.value        // run 2 completes and applies its result
        await gate.release()                    // run 1 resumes — but was cancelled
        await staleTask?.value

        #expect(viewModel.currentVersion == "0.57.0")
        #expect(checker.checkCallCount == 1, "the superseded run must not reach the checker")
        #expect(viewModel.isChecking == false)
    }

    // MARK: - previewRenaming(_:)

    @Test("previewRenaming with nil configPath does nothing")
    func testApplyRenamingNilConfigPathDoesNothing() {
        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: nil
        )

        let rule = RenamedRuleInfo(id: "test", oldRuleId: "old_rule", newRuleId: "new_rule", message: "Renamed")
        viewModel.previewRenaming(rule)

        #expect(viewModel.error == nil)
    }

    @Test("previewRenaming shows the rename, and saves it once it is reviewed")
    func testApplyRenamingSucceedsWithValidFile() throws {
        let yaml = "disabled_rules:\n  - old_rule\nopt_in_rules:\n  - keep_rule\n"
        let (configPath, tempDir) = try makeTempConfigURL(yaml: yaml)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: configPath
        )

        let rule = RenamedRuleInfo(id: "test", oldRuleId: "old_rule", newRuleId: "new_rule", message: "Renamed")
        viewModel.previewRenaming(rule)

        #expect(viewModel.error == nil)
        #expect(viewModel.preview.diff?.before == yaml)
        let renamed = yaml.replacing("old_rule", with: "new_rule")
        #expect(viewModel.preview.diff?.after == renamed)
        #expect(try String(contentsOf: configPath, encoding: .utf8) == yaml, "nothing is saved yet")

        try viewModel.preview.save()
        #expect(viewModel.preview.diff == nil)
        #expect(try String(contentsOf: configPath, encoding: .utf8) == renamed)
    }

    @Test("previewRenaming stores error when config file does not exist")
    func testApplyRenamingErrorOnMissingFile() {
        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: URL(fileURLWithPath: "/nonexistent/path/.swiftlint.yml")
        )

        let rule = RenamedRuleInfo(id: "test", oldRuleId: "old_rule", newRuleId: "new_rule", message: "Renamed")
        viewModel.previewRenaming(rule)

        #expect(viewModel.error != nil)
    }

    // MARK: - previewAllFixes()

    @Test("previewAllFixes with nil report does nothing")
    func testApplyAllFixesNilReportDoesNothing() {
        let viewModel = VersionCompatibilityViewModel(
            checker: SpyCompatibilityChecker(),
            swiftLintCLI: SpyCompatibilityCLI(),
            configPath: nil
        )

        viewModel.previewAllFixes()

        #expect(viewModel.error == nil)
    }
}
