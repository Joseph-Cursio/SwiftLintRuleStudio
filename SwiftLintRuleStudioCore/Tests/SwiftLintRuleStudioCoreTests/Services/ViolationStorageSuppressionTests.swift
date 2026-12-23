//
//  ViolationStorageSuppressionTests.swift
//  SwiftLintRuleStudioTests
//
//  Suppression and resolution tests for ViolationStorageActor
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ViolationStorageSuppressionTests {
    @Test("ViolationStorageActor suppresses violations")
    func testSuppressViolations() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()

        let violations = [ViolationStorageTestHelpers.createTestViolation()]
        try await storage.storeViolations(violations, for: workspaceId)

        try await storage.suppressViolations([violations[0].id], reason: "Not applicable")

        let fetched = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(fetched.count == 1)
        let violation = try #require(fetched.first)
        #expect(violation.suppressed)
        #expect(violation.suppressionReason == "Not applicable")
    }

    @Test("ViolationStorageActor resolves violations")
    func testResolveViolations() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()

        let violations = [ViolationStorageTestHelpers.createTestViolation()]
        try await storage.storeViolations(violations, for: workspaceId)

        try await storage.resolveViolations([violations[0].id])

        let fetched = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        #expect(fetched.count == 1)
        let violation = try #require(fetched.first)
        #expect(violation.resolvedAt != nil)
    }

    @Test("Marking a violation that is marked already leaves its reason and date as they were")
    func markingAgainKeepsFirstMark() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let resolvedAt = Date(timeIntervalSince1970: 1_000_000)
        let marked = Violation(
            ruleID: "force_cast",
            filePath: "A.swift",
            line: 12,
            severity: .error,
            message: "Force casts should be avoided",
            resolvedAt: resolvedAt,
            suppressed: true,
            suppressionReason: "Objective-C returns Any"
        )
        let unmarked = ViolationStorageTestHelpers.createTestViolation()
        try await storage.storeViolations([marked, unmarked], for: workspaceId)

        try await storage.suppressViolations([marked.id, unmarked.id], reason: "Suppressed together")
        try await storage.resolveViolations([marked.id, unmarked.id])

        let fetched = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        let first = try #require(fetched.first { $0.id == marked.id })
        #expect(first.suppressionReason == "Objective-C returns Any")
        #expect(first.resolvedAt == resolvedAt)
        let second = try #require(fetched.first { $0.id == unmarked.id })
        #expect(second.suppressionReason == "Suppressed together")
        #expect(second.resolvedAt != nil)
    }

    @Test("A mark comes off the violations it's taken off, and only that mark")
    func takesMarksOff() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let violations = (0..<3).map { _ in ViolationStorageTestHelpers.createTestViolation() }
        let identifiers = violations.map(\.id)
        try await storage.storeViolations(violations, for: workspaceId)
        try await storage.suppressViolations(identifiers, reason: "Not applicable")
        try await storage.resolveViolations(identifiers)

        try await storage.unsuppressViolations([identifiers[0]])
        try await storage.reopenViolations([identifiers[1]])

        let fetched = try await storage.fetchViolations(filter: .all, workspaceId: workspaceId)
        let byID = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
        let stored = try identifiers.map { try #require(byID[$0]) }
        #expect(stored.map(\.suppressed) == [false, true, true])
        #expect(stored.map(\.suppressionReason) == [nil, "Not applicable", "Not applicable"])
        #expect(stored.map { $0.resolvedAt != nil } == [true, false, true])
    }

    @Test("Only open violations count as current for a rule")
    func countsOpenViolations() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        let workspaceId = UUID()
        let violations = (0..<4).map { _ in ViolationStorageTestHelpers.createTestViolation() }
        try await storage.storeViolations(violations, for: workspaceId)
        try await storage.suppressViolations([violations[0].id], reason: "Not applicable")
        try await storage.resolveViolations([violations[1].id])

        let filter = ViolationFilter.current(of: violations[0].ruleID)

        #expect(try await storage.getViolationCount(filter: filter, workspaceId: workspaceId) == 2)
    }
}
