//
//  ViolationMatchingTests.swift
//  SwiftLintRuleStudioTests
//
//  Which violations of an analysis are recognized as those of the one before, by their line of code
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ViolationMatchingTests {
    /// Violations of one rule in one file, by line number, with the code of the line. Nil is a file that couldn't be
    /// read.
    struct Edit: Sendable {
        let title: String
        let before: [(line: Int, code: String?)]
        let suppressed: [Int]
        let after: [(line: Int, code: String?)]
        let stillSuppressed: [Int]
    }

    nonisolated private static let edits = [
        Edit(
            title: "lines added above",
            before: [(12, "a")], suppressed: [12],
            after: [(20, "a")], stillSuppressed: [20]
        ),
        Edit(
            title: "another violation where it was",
            before: [(12, "a")], suppressed: [12],
            after: [(12, "b"), (13, "a")], stillSuppressed: [13]
        ),
        Edit(
            title: "its line deleted, and the next one moved up to its number",
            before: [(12, "a"), (13, "b")], suppressed: [12],
            after: [(12, "b")], stillSuppressed: []
        ),
        Edit(title: "its line edited", before: [(12, "a")], suppressed: [12], after: [(12, "b")], stillSuppressed: []),
        Edit(
            title: "two lines swapped",
            before: [(12, "a"), (13, "b")], suppressed: [12],
            after: [(12, "b"), (13, "a")], stillSuppressed: [13]
        ),
        Edit(
            title: "equal lines moved onto each other's numbers",
            before: [(10, "}"), (20, "}"), (30, "}")], suppressed: [10],
            after: [(20, "}"), (30, "}"), (40, "}")], stillSuppressed: [20]
        ),
        Edit(
            title: "an equal line added below",
            before: [(10, "}"), (20, "}")], suppressed: [10],
            after: [(10, "}"), (20, "}"), (30, "}")], stillSuppressed: [10]
        ),
        Edit(
            title: "one of two equal lines gone, and another added below the one that stayed",
            before: [(20, "}"), (50, "}")], suppressed: [20],
            after: [(50, "}"), (90, "}")], stillSuppressed: []
        ),
        Edit(
            title: "the same, with two violations in each line",
            before: [(20, "}"), (20, "}"), (50, "}"), (50, "}")], suppressed: [20],
            after: [(50, "}"), (50, "}"), (90, "}"), (90, "}")], stillSuppressed: []
        ),
        Edit(
            title: "a line added between equal lines, which moved one onto the next one's number",
            before: [(10, "}"), (12, "}"), (14, "}")], suppressed: [14],
            after: [(10, "}"), (14, "}"), (16, "}")], stillSuppressed: [16]
        ),
        Edit(
            title: "the same, with an equal line among those added",
            before: [(10, "}"), (12, "}"), (14, "}")], suppressed: [14],
            after: [(10, "}"), (11, "}"), (14, "}"), (16, "}")], stillSuppressed: [16]
        ),
        Edit(
            title: "lines added in two places between lines that are close together",
            before: [(1, "}"), (2, "}"), (3, "}"), (4, "}"), (5, "}"), (6, "}")], suppressed: [3],
            after: [(2, "}"), (3, "}"), (4, "}"), (6, "}"), (7, "}"), (8, "}")], stillSuppressed: [4]
        ),
        Edit(
            title: "lines added between equal lines",
            before: [(10, "}"), (20, "}"), (30, "}")], suppressed: [10, 30],
            after: [(10, "}"), (25, "}"), (37, "}")], stillSuppressed: [10, 37]
        ),
        Edit(
            title: "an equal line added above, which moved the others onto each other's numbers",
            before: [(10, "}"), (11, "}")], suppressed: [11],
            after: [(3, "}"), (11, "}"), (12, "}")], stillSuppressed: [12]
        ),
        Edit(
            title: "the first of three equal lines gone, which moved the last onto the second's number",
            before: [(10, "}"), (20, "}"), (30, "}")], suppressed: [20],
            after: [(10, "}"), (20, "}")], stillSuppressed: [20]
        ),
        Edit(
            title: "the first of three equal lines gone, and the others moved up",
            before: [(12, "}"), (15, "}"), (30, "}")], suppressed: [12],
            after: [(12, "}"), (27, "}")], stillSuppressed: []
        ),
        Edit(
            title: "one of two equal lines gone, and the other moved",
            before: [(10, "}"), (20, "}")], suppressed: [10],
            after: [(15, "}")], stillSuppressed: []
        ),
        Edit(
            title: "one of two equal lines gone, with both suppressed",
            before: [(10, "}"), (20, "}")], suppressed: [10, 20],
            after: [(15, "}")], stillSuppressed: [15]
        ),
        Edit(
            title: "stored by a version that didn't keep the code",
            before: [(12, nil), (13, nil)], suppressed: [12],
            after: [(12, "a"), (15, "b")], stillSuppressed: [12]
        ),
        Edit(
            title: "a file that can't be read this time",
            before: [(12, "a")], suppressed: [12],
            after: [(12, nil)], stillSuppressed: [12]
        ),
    ]

    private func violation(line: Int, code: String?) -> Violation {
        var violation = Violation(
            ruleID: "force_cast", filePath: "A.swift", line: line, severity: .error, message: "Force cast"
        )
        violation.lineFingerprint = code
        return violation
    }

    @Test("A suppression goes with its line of code", arguments: edits)
    func suppressionFollowsLineOfCode(edit: Edit) async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let before = edit.before.map { violation(line: $0.line, code: $0.code) }
        try await storage.storeViolations(before, for: workspaceId)
        let marked = before.filter { edit.suppressed.contains($0.line) }.map(\.id)
        try await storage.suppressViolations(marked, reason: "Not applicable")

        try await storage.storeViolations(edit.after.map { violation(line: $0.line, code: $0.code) }, for: workspaceId)

        let stored = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(stored.count == edit.after.count)
        #expect(stored.filter(\.suppressed).map(\.line).sorted() == edit.stillSuppressed, "\(edit.title)")
    }

    @Test("Violations in one place that say something else keep their own marks")
    func tellsMessagesApart() async throws {
        func unneeded(_ rule: String) -> Violation {
            var violation = Violation(
                ruleID: "superfluous_disable_command", filePath: "A.swift", line: 3, severity: .warning, message: rule,
                column: 4
            )
            violation.lineFingerprint = "a"
            return violation
        }
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let before = [unneeded("force_cast"), unneeded("force_try")]
        try await storage.storeViolations(before, for: workspaceId)
        try await storage.suppressViolations([before[0].id], reason: "Not applicable")

        try await storage.storeViolations([unneeded("force_try")], for: workspaceId)

        let stored = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(stored.map(\.suppressed) == [false])
    }

    @Test("A mark recognized by its line of code isn't lost to one stored without it")
    func keepsRecognizedMark() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let before = [violation(line: 13, code: "b"), violation(line: 14, code: nil)]
        try await storage.storeViolations(before, for: workspaceId)
        try await storage.suppressViolations([before[0].id], reason: "Not applicable")

        let after = [violation(line: 13, code: "a"), violation(line: 14, code: "b")]
        try await storage.storeViolations(after, for: workspaceId)

        let stored = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(stored.filter(\.suppressed).map(\.line) == [14])
    }

    @Test("Thousands of equal lines are matched quickly, with one added in the middle")
    func matchesManyEqualLines() {
        let lines = 1...30_000
        let states = lines.map { line in
            let place = ViolationMatching.Place(
                ruleID: "force_cast", filePath: "A.swift", line: line, column: nil, message: "Force cast",
                lineFingerprint: ""
            )
            return ViolationMatching.State(
                place: place, detectedAt: .now, resolvedAt: nil, suppressed: line == 20_000, suppressionReason: nil
            )
        }
        let after = lines.map { violation(line: $0 < 15_000 ? $0 : $0 + 2, code: "") }
            + [violation(line: 15_001, code: "")]

        let clock = ContinuousClock()
        var carried: [Violation] = []
        let duration = clock.measure { carried = ViolationMatching.carryingForward(onto: after, from: states) }

        #expect(carried.filter(\.suppressed).map(\.line) == [20_002])
        #expect(duration < .seconds(10), "\(duration)")
    }

    @Test("A line that couldn't be read in one analysis is still known in the next")
    func keepsFingerprintOfUnreadableLine() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let first = violation(line: 12, code: "a")
        try await storage.storeViolations([first], for: workspaceId)
        try await storage.suppressViolations([first.id], reason: "Not applicable")

        try await storage.storeViolations([violation(line: 12, code: nil)], for: workspaceId)
        try await storage.storeViolations([violation(line: 20, code: "a")], for: workspaceId)

        let stored = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(stored.map(\.suppressed) == [true])
    }

    @Test("A database from before lines were fingerprinted keeps its violations and their marks")
    func upgradesOlderDatabase() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        let workspaceId = UUID()
        let older = try SQLiteDatabase.open(at: path, useInMemory: false)
        try older.execute("""
        CREATE TABLE violations (
            id TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, rule_id TEXT NOT NULL, file_path TEXT NOT NULL,
            line INTEGER NOT NULL, column INTEGER, severity TEXT NOT NULL, message TEXT NOT NULL,
            detected_at REAL NOT NULL, resolved_at REAL, suppressed INTEGER NOT NULL DEFAULT 0, suppression_reason TEXT
        );
        """)
        try older.execute("""
        INSERT INTO violations VALUES ('\(UUID().uuidString)', '\(workspaceId.uuidString)', 'force_cast', 'A.swift',
            12, NULL, 'error', 'Force cast', 1000, NULL, 1, 'Not applicable');
        """)
        older.close()

        // Opened twice, since the second time the column is there already.
        _ = try ViolationStorageActor(databasePath: path)
        let storage = try ViolationStorageActor(databasePath: path)
        try await storage.storeViolations([violation(line: 12, code: "a")], for: workspaceId)
        try await storage.storeViolations([violation(line: 20, code: "a")], for: workspaceId)

        let stored = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(stored.map(\.line) == [20])
        #expect(stored.map(\.suppressionReason) == ["Not applicable"])
    }

    @Test("An exported violation has no fingerprint of its line")
    func exportLeavesOutFingerprint() throws {
        let data = try JSONEncoder().encode(violation(line: 12, code: "a"))

        #expect(try #require(String(data: data, encoding: .utf8)).contains("force_cast"))
        #expect(try #require(String(data: data, encoding: .utf8)).contains("ingerprint") == false)
    }
}
