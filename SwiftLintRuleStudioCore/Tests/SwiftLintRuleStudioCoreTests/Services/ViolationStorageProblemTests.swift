//
//  ViolationStorageProblemTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The app opens when it can't use its violations database, which used to quit it (issue #383).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct ViolationStorageProblemTests {
    private func container(databasePath: URL) throws -> DependencyContainer {
        let defaults = try #require(UserDefaults(suiteName: "test.ViolationStorageProblem.\(UUID().uuidString)"))
        return DependencyContainer(
            swiftLintCLI: MockSwiftLintCLIActor(),
            violationDatabasePath: databasePath,
            userDefaults: defaults
        )
    }

    /// Violations are kept while the app runs, whatever became of the file.
    private func expectWorkingStorage(in container: DependencyContainer) async throws {
        let workspaceId = UUID()
        let violation = ViolationStorageTestHelpers.createTestViolation()
        try await container.violationStorage.storeViolations([violation], for: workspaceId)
        try await container.violationStorage.resolveViolations([violation.id])
        let stored = try await container.violationStorage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(stored.map(\.id) == [violation.id])
        #expect(stored.first?.resolvedAt != nil)
    }

    /// A database from before `line_fingerprint`, which the app has to write to when it opens.
    private func makeOldDatabase(at path: URL) throws {
        let database = try SQLiteDatabase.open(at: path, useInMemory: false)
        try database.execute("""
        CREATE TABLE violations (
            id TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, rule_id TEXT NOT NULL, file_path TEXT NOT NULL,
            line INTEGER NOT NULL, column INTEGER, severity TEXT NOT NULL, message TEXT NOT NULL,
            detected_at REAL NOT NULL, resolved_at REAL, suppressed INTEGER NOT NULL DEFAULT 0, suppression_reason TEXT
        );
        """)
    }

    @Test("a damaged database is left as it is, and violations are kept in memory")
    func damaged() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        let contents = Data(String(repeating: "This is no database. ", count: 100).utf8)
        try contents.write(to: path)

        let container = try container(databasePath: path)

        #expect(container.violationStorageProblem
            == ViolationStorageProblem(databasePath: path, reason: "file is not a database"))
        try await expectWorkingStorage(in: container)
        #expect(try Data(contentsOf: path) == contents)
    }

    @Test("a read-only database that has to be updated is left as it is")
    func readOnly() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        try makeOldDatabase(at: path)
        let contents = try Data(contentsOf: path)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: path.path)

        let container = try container(databasePath: path)

        #expect(container.violationStorageProblem?.reason == "attempt to write a readonly database")
        try await expectWorkingStorage(in: container)
        #expect(try Data(contentsOf: path) == contents)
    }

    @Test("a database that can only be updated in part is left as it is")
    func partlyUpdated() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        try makeOldDatabase(at: path)
        // The column can be added, but then the name of the table to add is taken.
        try SQLiteDatabase.open(at: path, useInMemory: false)
            .execute("CREATE INDEX workspace_analyses ON violations(rule_id);")
        let contents = try Data(contentsOf: path)

        let container = try container(databasePath: path)

        #expect(container.violationStorageProblem?.reason == "there is already an index named workspace_analyses")
        try await expectWorkingStorage(in: container)
        #expect(try Data(contentsOf: path) == contents)
    }

    @Test("a database that another program keeps locked is used again once it is free")
    func locked() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        try makeOldDatabase(at: path)
        let otherProgram = try SQLiteDatabase.open(at: path, useInMemory: false)
        try otherProgram.execute("BEGIN IMMEDIATE;")

        let duringLock = try container(databasePath: path)
        #expect(duringLock.violationStorageProblem?.reason == "database is locked")
        try await expectWorkingStorage(in: duringLock)

        try otherProgram.execute("COMMIT;")
        #expect(try container(databasePath: path).violationStorageProblem == nil)
    }

    @Test("without the database's folder, violations are kept in memory")
    func missingFolder() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        ViolationStorageTestHelpers.cleanupTempDatabase(path)

        let container = try container(databasePath: path)

        #expect(container.violationStorageProblem?.reason.hasPrefix("Database directory does not exist") == true)
        #expect(container.violationStorageProblem?.fileExists == false)
        try await expectWorkingStorage(in: container)
    }

    @Test("a database that works is used, and nothing is wrong")
    func working() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        let workspaceId = UUID()
        let violation = ViolationStorageTestHelpers.createTestViolation()

        let earlier = try container(databasePath: path)
        #expect(earlier.violationStorageProblem == nil)
        try await earlier.violationStorage.storeViolations([violation], for: workspaceId)

        let later = try container(databasePath: path)
        #expect(later.violationStorageProblem == nil)
        #expect(try await later.violationStorage.fetchViolations(filter: .all, workspaceId: workspaceId).map(\.id)
            == [violation.id])
    }
}
