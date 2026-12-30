//
//  ConfigVersionHistoryViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for ConfigVersionHistoryViewModel state management and service delegation
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
final class SpyVersionHistoryService: ConfigVersionHistoryServiceProtocol {
    var backupsToReturn: [ConfigBackup]
    private let diffResult: YAMLConfigurationEngine.ConfigDiff?
    private let shouldThrowOnRestore: Bool
    private let shouldThrowOnPrune: Bool
    var shouldThrowOnDiff: Bool

    var listBackupsCallCount = 0
    var lastListBackupsPath: URL?
    var restoreCallCount = 0
    var pruneCallCount = 0
    /// The (before, after) backup ids of each diff asked for.
    var diffCalls: [(before: String, after: String)] = []
    var lastPruneKeepCount: Int?

    init(
        backups: [ConfigBackup] = [],
        diffResult: YAMLConfigurationEngine.ConfigDiff? = nil,
        shouldThrowOnRestore: Bool = false,
        shouldThrowOnPrune: Bool = false,
        shouldThrowOnDiff: Bool = false
    ) {
        self.backupsToReturn = backups
        self.diffResult = diffResult
        self.shouldThrowOnRestore = shouldThrowOnRestore
        self.shouldThrowOnPrune = shouldThrowOnPrune
        self.shouldThrowOnDiff = shouldThrowOnDiff
    }

    func listBackups(for configPath: URL) -> [ConfigBackup] {
        listBackupsCallCount += 1
        lastListBackupsPath = configPath
        return backupsToReturn
    }

    func loadBackup(_: ConfigBackup) throws -> String { "" }

    func restoreBackup(_: ConfigBackup, to _: URL) throws {
        restoreCallCount += 1
        if shouldThrowOnRestore {
            throw NSError(domain: "SpyError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Restore failed"])
        }
    }

    func diffBetween(
        _ first: ConfigBackup,
        _ second: ConfigBackup,
        of _: URL
    ) throws -> YAMLConfigurationEngine.ConfigDiff {
        diffCalls.append((first.id, second.id))
        if shouldThrowOnDiff {
            throw NSError(domain: "SpyError", code: 2, userInfo: [NSLocalizedDescriptionKey: "Diff failed"])
        }
        return diffResult ?? YAMLConfigurationEngine.ConfigDiff(
            addedRules: [], removedRules: [], modifiedRules: [], before: "", after: ""
        )
    }

    func pruneOldBackups(for _: URL, keepCount: Int) throws {
        pruneCallCount += 1
        lastPruneKeepCount = keepCount
        if shouldThrowOnPrune {
            throw NSError(domain: "SpyError", code: 3, userInfo: [NSLocalizedDescriptionKey: "Prune failed"])
        }
    }
}

@MainActor
struct ConfigVersionHistoryViewModelTests {

    // MARK: - Helpers

    private func makeBackup(
        timestamp: Date = Date.now,
        fileSize: Int64 = 512
    ) -> ConfigBackup {
        let path = URL(fileURLWithPath: "/tmp/.swiftlint.yml.\(Int(timestamp.timeIntervalSince1970)).backup")
        return ConfigBackup(
            id: path.lastPathComponent,
            path: path,
            timestamp: timestamp,
            fileSize: fileSize
        )
    }

    private func makeDiff(addedRules: [String] = ["new_rule"]) -> YAMLConfigurationEngine.ConfigDiff {
        YAMLConfigurationEngine.ConfigDiff(
            addedRules: addedRules,
            removedRules: [],
            modifiedRules: [],
            before: "",
            after: ""
        )
    }

    private static let configPath = URL(fileURLWithPath: "/tmp/.swiftlint.yml")

    // MARK: - Initial State

    @Test("Initial state has empty backups and no selection")
    func testInitialState() {
        let service = SpyVersionHistoryService()
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: nil)
        #expect(viewModel.backups.isEmpty)
        #expect(viewModel.selectedBackup == nil)
        #expect(viewModel.comparisonBackup == nil)
        #expect(viewModel.currentDiff == nil)
        #expect(viewModel.isLoading == false)
        #expect(viewModel.restorePreview.diff == nil)
        #expect(viewModel.error == nil)
    }

    // MARK: - loadBackups

    @Test("loadBackups with nil configPath returns empty list and does not call service")
    func testLoadBackupsNilPath() {
        let service = SpyVersionHistoryService()
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: nil)
        viewModel.loadBackups()
        #expect(viewModel.backups.isEmpty)
        #expect(service.listBackupsCallCount == 0)
    }

    @Test("loadBackups populates backups from service and clears isLoading")
    func testLoadBackupsPopulates() {
        let backup1 = makeBackup(timestamp: Date(timeIntervalSince1970: 1_000))
        let backup2 = makeBackup(timestamp: Date(timeIntervalSince1970: 2_000))
        let service = SpyVersionHistoryService(backups: [backup1, backup2])
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.loadBackups()

        #expect(viewModel.backups.count == 2)
        #expect(viewModel.isLoading == false)
        #expect(service.listBackupsCallCount == 1)
    }

    @Test("loadBackups passes the correct configPath to the service")
    func testLoadBackupsPassesCorrectPath() {
        let expectedPath = URL(fileURLWithPath: "/project/.swiftlint.yml")
        let service = SpyVersionHistoryService()
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: expectedPath)

        viewModel.loadBackups()

        #expect(service.lastListBackupsPath == expectedPath)
    }

    // MARK: - selectForComparison state machine

    @Test("First selectForComparison call sets selectedBackup only")
    func testFirstSelectionSetsSelectedBackup() {
        let backup = makeBackup()
        let service = SpyVersionHistoryService(backups: [backup])
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.selectForComparison(backup)

        #expect(viewModel.selectedBackup?.id == backup.id)
        #expect(viewModel.comparisonBackup == nil)
        #expect(viewModel.currentDiff == nil)
    }

    @Test("Second selectForComparison call sets comparisonBackup and generates diff")
    func testSecondSelectionGeneratesDiff() {
        let backup1 = makeBackup(timestamp: Date(timeIntervalSince1970: 1_000))
        let backup2 = makeBackup(timestamp: Date(timeIntervalSince1970: 2_000))
        let diff = makeDiff(addedRules: ["force_cast"])
        let service = SpyVersionHistoryService(backups: [backup1, backup2], diffResult: diff)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.selectForComparison(backup1)
        viewModel.selectForComparison(backup2)

        #expect(viewModel.selectedBackup?.id == backup1.id)
        #expect(viewModel.comparisonBackup?.id == backup2.id)
        #expect(viewModel.currentDiff?.addedRules.contains("force_cast") == true)
    }

    @Test("Third selectForComparison call resets selection to the new backup")
    func testThirdSelectionResetsState() {
        let backup1 = makeBackup(timestamp: Date(timeIntervalSince1970: 1_000))
        let backup2 = makeBackup(timestamp: Date(timeIntervalSince1970: 2_000))
        let backup3 = makeBackup(timestamp: Date(timeIntervalSince1970: 3_000))
        let service = SpyVersionHistoryService(backups: [backup1, backup2, backup3])
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.selectForComparison(backup1)
        viewModel.selectForComparison(backup2)
        viewModel.selectForComparison(backup3)

        #expect(viewModel.selectedBackup?.id == backup3.id)
        #expect(viewModel.comparisonBackup == nil)
        #expect(viewModel.currentDiff == nil)
    }

    @Test("Diff generation error is stored in error property")
    func testDiffGenerationErrorStoredInError() {
        let backup1 = makeBackup(timestamp: Date(timeIntervalSince1970: 1_000))
        let backup2 = makeBackup(timestamp: Date(timeIntervalSince1970: 2_000))
        let service = SpyVersionHistoryService(shouldThrowOnDiff: true)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.selectForComparison(backup1)
        viewModel.selectForComparison(backup2)

        #expect(viewModel.error != nil)
        #expect(viewModel.currentDiff == nil)
    }

    // MARK: - clearComparison

    @Test("clearComparison resets all selection state to nil")
    func testClearComparison() {
        let backup1 = makeBackup(timestamp: Date(timeIntervalSince1970: 1_000))
        let backup2 = makeBackup(timestamp: Date(timeIntervalSince1970: 2_000))
        let diff = makeDiff()
        let service = SpyVersionHistoryService(diffResult: diff)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.selectForComparison(backup1)
        viewModel.selectForComparison(backup2)
        #expect(viewModel.comparisonBackup != nil && viewModel.currentDiff != nil, "a comparison to clear")
        viewModel.clearComparison()

        #expect(viewModel.selectedBackup == nil)
        #expect(viewModel.comparisonBackup == nil)
        #expect(viewModel.currentDiff == nil)
    }

    // MARK: - previewRestore

    private static let differingDiff = YAMLConfigurationEngine.ConfigDiff(
        addedRules: [], removedRules: [], modifiedRules: [], before: "a", after: "b"
    )

    @Test("previewRestore shows the current file against the backup, and restores nothing yet")
    func testPreviewRestore() {
        let backup = makeBackup()
        let service = SpyVersionHistoryService(diffResult: Self.differingDiff)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.previewRestore(backup)

        #expect(viewModel.restorePreview.diff != nil)
        #expect(viewModel.restorePreview.note?.contains(backup.formattedDate) == true)
        #expect(service.diffCalls.map(\.after) == [backup.id])
        #expect(service.restoreCallCount == 0)
    }

    @Test("Saving the preview delegates to service and reloads backups")
    func testRestoreCallsService() throws {
        let backup = makeBackup()
        let service = SpyVersionHistoryService(backups: [backup], diffResult: Self.differingDiff)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.previewRestore(backup)
        try viewModel.restorePreview.save()

        #expect(service.restoreCallCount == 1)
        #expect(viewModel.restorePreview.diff == nil)
        #expect(viewModel.error == nil)
        // loadBackups is called again after restore
        #expect(service.listBackupsCallCount == 1)
    }

    @Test("A version the file already is has nothing to restore")
    func testRestoreOfTheSameText() throws {
        let service = SpyVersionHistoryService()
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.previewRestore(makeBackup())
        #expect(viewModel.restorePreview.isNeeded == false)
        #expect(viewModel.restorePreview.unsavedChange == nil)
        #expect(viewModel.restorePreview.note?.contains("is the same as") == true)
        try viewModel.restorePreview.save()

        #expect(service.restoreCallCount == 0)
    }

    @Test("previewRestore with nil configPath does nothing")
    func testPreviewRestoreNilPath() {
        let service = SpyVersionHistoryService(diffResult: Self.differingDiff)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: nil)

        viewModel.previewRestore(makeBackup())

        #expect(viewModel.restorePreview.diff == nil)
        #expect(service.restoreCallCount == 0)
    }

    @Test("A restore that fails throws, and stays under review")
    func testRestoreError() {
        let service = SpyVersionHistoryService(diffResult: Self.differingDiff, shouldThrowOnRestore: true)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.previewRestore(makeBackup())
        #expect(throws: (any Error).self) { try viewModel.restorePreview.save() }

        #expect(viewModel.restorePreview.diff != nil)
    }

    // MARK: - pruneOld

    @Test("pruneOld delegates to service with correct keepCount and reloads backups")
    func testPruneOldDelegates() {
        let service = SpyVersionHistoryService()
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.pruneOld(keepCount: 3)

        #expect(service.pruneCallCount == 1)
        #expect(service.lastPruneKeepCount == 3)
        // loadBackups is called after prune
        #expect(service.listBackupsCallCount == 1)
    }

    @Test("pruneOld on service error stores error property")
    func testPruneOldError() {
        let service = SpyVersionHistoryService(shouldThrowOnPrune: true)
        let viewModel = ConfigVersionHistoryViewModel(service: service, configPath: Self.configPath)

        viewModel.pruneOld(keepCount: 5)

        #expect(viewModel.error != nil)
    }
}
