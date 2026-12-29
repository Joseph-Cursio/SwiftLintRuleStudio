//
//  ViolationStorageIndexTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The indexes of the violations database, of which only the first was ever created (issue #184).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ViolationStorageIndexTests {
    private static let expected = ["idx_violations_workspace", "idx_violations_workspace_rule"]

    /// The text in `column` of every row `sql` gives.
    private func texts(_ sql: String, in database: SQLiteDatabase, column: Int32 = 0) throws -> [String] {
        let statement = try database.prepare(sql)
        var texts: [String] = []
        while statement.step() == .row {
            try texts.append(#require(statement.columnText(at: column)))
        }
        return texts
    }

    private func indexes(in database: SQLiteDatabase) throws -> [String] {
        try texts(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%' ORDER BY name;",
            in: database
        )
    }

    @Test("a new database has every index of the schema")
    func newDatabase() throws {
        let database = try SQLiteDatabase.open(at: URL(fileURLWithPath: ":memory:"), useInMemory: true)
        try ViolationStorageActor.createSchema(in: database)

        #expect(try indexes(in: database) == Self.expected)
    }

    @Test("a database from before gains the index it lacks, and keeps its violations")
    func olderDatabase() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        let workspaceId = UUID()
        let violation = ViolationStorageTestHelpers.createTestViolation()
        let earlier = try ViolationStorageActor(databasePath: path)
        try await earlier.storeViolations([violation], for: workspaceId)
        try await earlier.executeSQL("DROP INDEX idx_violations_workspace_rule;")
        await earlier.closeDatabase()

        let storage = try ViolationStorageActor(databasePath: path)

        #expect(try indexes(in: SQLiteDatabase.open(at: path, useInMemory: false)) == Self.expected)
        #expect(try await storage.fetchViolations(filter: .all, workspaceId: workspaceId).map(\.id) == [violation.id])
    }

    /// An index only saves time, so lacking one is no reason to do without the database.
    @Test("a database that can't be written now opens without the index it lacks, and gains it later")
    func databaseInUse() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        let earlier = try ViolationStorageActor(databasePath: path)
        try await earlier.executeSQL("DROP INDEX idx_violations_workspace_rule;")
        await earlier.closeDatabase()
        let otherApp = try SQLiteDatabase.open(at: path, useInMemory: false)
        try otherApp.execute("BEGIN IMMEDIATE;")

        let storage = try ViolationStorageActor(databasePath: path)
        #expect(try await storage.fetchViolations(filter: .all, workspaceId: nil).isEmpty)
        #expect(try indexes(in: otherApp) == ["idx_violations_workspace"])

        try otherApp.execute("COMMIT;")
        _ = try ViolationStorageActor(databasePath: path)
        #expect(try indexes(in: otherApp) == Self.expected)
    }

    @Test("a count for one rule in a workspace looks up both, and a fetch looks up the workspace", arguments: [
        ("SELECT COUNT(*) FROM violations WHERE workspace_id = 'w' AND rule_id IN ('r') AND suppressed = 0 "
            + "AND resolved_at IS NULL;",
         "USING INDEX idx_violations_workspace_rule (workspace_id=? AND rule_id=?)"),
        ("SELECT * FROM violations WHERE workspace_id = 'w' ORDER BY detected_at DESC;",
         "USING INDEX idx_violations_workspace (workspace_id=?)"),
    ])
    func indexesAreUsed(query: String, use: String) throws {
        let database = try SQLiteDatabase.open(at: URL(fileURLWithPath: ":memory:"), useInMemory: true)
        try ViolationStorageActor.createSchema(in: database)

        // Each row of the plan has its text in the fourth column.
        let plan = try texts("EXPLAIN QUERY PLAN " + query, in: database, column: 3)
        #expect(plan.contains { $0.hasSuffix(use) }, "\(plan)")
    }
}
