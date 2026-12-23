//
//  ViolationOpenCountTests.swift
//  SwiftLintRuleStudioTests
//
//  The counts that leave marked violations out
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct ViolationOpenCountTests {
    private func violation(suppressed: Bool = false, resolved: Bool = false) -> Violation {
        var violation = ViolationInspectorViewModelTestHelpers.createTestViolation(suppressed: suppressed)
        violation.resolvedAt = resolved ? .now : nil
        return violation
    }

    private func viewModel(
        with violations: [Violation],
        showDockBadge: @escaping (String?) -> Void
    ) async throws -> ViolationInspectorViewModel {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        storage.storedViolations = violations
        let viewModel = await ViolationInspectorViewModelTestHelpers.createViolationInspectorViewModel(
            violationStorage: storage
        )
        viewModel.showDockBadge = showDockBadge
        try await viewModel.loadViolations(for: UUID())
        return viewModel
    }

    @Test("The Dock and the notification after an analysis count open violations, and the list has them all")
    func countsOpenViolations() async throws {
        let marked = [violation(suppressed: true), violation(resolved: true)]
        try await expectCounts(of: [], badge: nil, message: "No violations found")
        try await expectCounts(of: [violation()], badge: "1", message: "1 violation found")
        try await expectCounts(of: [violation(), violation()], badge: "2", message: "2 violations found")
        try await expectCounts(of: marked, badge: nil, message: "No open violations")
        try await expectCounts(of: marked + [violation()], badge: "1", message: "1 open violation")
        try await expectCounts(of: marked + [violation(), violation()], badge: "2", message: "2 open violations")
    }

    private func expectCounts(of violations: [Violation], badge: String?, message: String) async throws {
        var badges: [String?] = []
        let viewModel = try await viewModel(with: violations) { badges.append($0) }
        #expect(badges.last == .some(badge))
        #expect(viewModel.analysisCompleteMessage == message)
        #expect(viewModel.violationCount == violations.count)
    }
}
