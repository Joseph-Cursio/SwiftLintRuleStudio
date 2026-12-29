//
//  ViolationStorageTestHelpers.swift
//  SwiftLintRuleStudioTests
//
//  Helper utilities for ViolationStorageActor tests
//

import Foundation
@testable import SwiftLintRuleStudioCore

/// Test helpers for violation storage tests
public enum ViolationStorageTestHelpers {
    /// Create an in-memory violation storage actor for isolated testing
    public static func createIsolatedStorage() async throws -> ViolationStorageActor {
        try await Task.detached {
            try await ViolationStorageActor(useInMemory: true)
        }.value
    }

    /// Create a temporary database file URL
    public static func createTempDatabase() throws -> URL {
        let tempDir = TestTempDirectory.make("violation")

        return tempDir.appendingPathComponent("test_violations.db")
    }

    /// Remove a temporary database directory
    public static func cleanupTempDatabase(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    /// Overwrites the pages of a database that hold rows, and leaves the first ones, which describe the
    /// tables. It then opens, but its rows can't be read. It needs some hundreds of violations.
    public static func damageDatabase(_ url: URL) throws {
        var contents = try Data(contentsOf: url)
        let page = 4_096
        for start in stride(from: page * 12, to: contents.count - page, by: page) {
            contents.replaceSubrange(start..<(start + page), with: Data(repeating: 0xAB, count: page))
        }
        try contents.write(to: url)
    }

    /// Create a test violation with default values
    public static func createTestViolation(
        ruleID: String = "test_rule",
        filePath: String = "Test.swift"
    ) -> Violation {
        Violation(
            ruleID: ruleID,
            filePath: filePath,
            line: 10,
            severity: .error,
            message: "Test violation",
            column: 5
        )
    }
}
