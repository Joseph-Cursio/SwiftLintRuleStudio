//
//  ViolationStorageAnalysisRecordTests.swift
//  SwiftLintRuleStudioTests
//
//  Which workspaces storage says have been analyzed. A clean analysis stores no violations, so
//  without a record of it a relaunched app took a clean workspace for one never analyzed (#173).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ViolationStorageAnalysisRecordTests {
    /// Runs `operation` on storage at `databasePath`, then closes it, as quitting the app does.
    private static func withLaunch<Result: Sendable>(
        at databasePath: URL,
        operation: (ViolationStorageActor) async throws -> Result
    ) async throws -> Result {
        let storage = try ViolationStorageActor(databasePath: databasePath)
        let result = try await operation(storage)
        await storage.closeDatabase()
        return result
    }

    @Test("A workspace analyzed clean still counts as analyzed after a relaunch")
    func cleanAnalysisSurvivesRelaunch() async throws {
        let databasePath = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(databasePath) }
        let workspace = try await WorkspaceAnalyzerTestHelpers.createTempWorkspace()
        defer { WorkspaceAnalyzerTestHelpers.cleanupTempWorkspace(workspace) }
        let mockCLI = WorkspaceAnalyzerTestHelpers.createMockSwiftLintCLIActor()
        await WorkspaceAnalyzerTestHelpers.setupMockCLI(mockCLI, output: Data("[]".utf8))

        try await Self.withLaunch(at: databasePath) { storage in
            #expect(try await storage.hasAnalysis(of: workspace.id) == false)
            _ = try await WorkspaceAnalyzerTestHelpers.withWorkspaceAnalyzer(
                swiftLintCLI: mockCLI,
                violationStorage: storage
            ) { analyzer in
                try await analyzer.analyze(workspace: workspace)
            }
        }

        let (analyzed, count, otherAnalyzed) = try await Self.withLaunch(at: databasePath) { storage in
            (
                try await storage.hasAnalysis(of: workspace.id),
                try await storage.getViolationCount(filter: .all, workspaceId: workspace.id),
                try await storage.hasAnalysis(of: UUID())
            )
        }
        #expect(analyzed)
        #expect(count == 0)
        #expect(!otherAnalyzed)
    }

    @Test("A database from before analyses were recorded opens, and its violations show an analysis")
    func databaseWithoutTheTable() async throws {
        let databasePath = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(databasePath) }
        let workspaceId = UUID()
        let violation = ViolationStorageTestHelpers.createTestViolation()
        try await Self.withLaunch(at: databasePath) { storage in
            try await storage.storeViolations([violation], for: workspaceId)
            try await storage.executeSQL("DROP TABLE workspace_analyses;")
        }

        try await Self.withLaunch(at: databasePath) { storage in
            #expect(try await storage.hasAnalysis(of: workspaceId))
            #expect(try await storage.getViolationCount(filter: .all, workspaceId: workspaceId) == 1)

            // Its next analysis comes back clean.
            try await storage.storeViolations([], for: workspaceId)
            try await storage.recordAnalysis(of: workspaceId, at: .now)
            #expect(try await storage.hasAnalysis(of: workspaceId))
        }
    }

    @Test("A workspace can be recorded again")
    func recordingTwice() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        try await storage.recordAnalysis(of: workspaceId, at: .distantPast)
        try await storage.recordAnalysis(of: workspaceId, at: .now)
        #expect(try await storage.hasAnalysis(of: workspaceId))
    }

    @Test("Deleting a workspace's violations forgets its analysis, and no other workspace's")
    func deletingForgetsTheAnalysis() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let (deleted, kept) = (UUID(), UUID())
        try await storage.recordAnalysis(of: deleted, at: .now)
        try await storage.recordAnalysis(of: kept, at: .now)

        try await storage.deleteViolations(for: deleted)

        #expect(try await storage.hasAnalysis(of: deleted) == false)
        #expect(try await storage.hasAnalysis(of: kept))
    }
}
