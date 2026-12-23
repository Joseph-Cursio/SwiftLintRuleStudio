//
//  ViolationUndoMarkTests.swift
//  SwiftLintRuleStudioTests
//
//  Taking a mark off a violation
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct ViolationUndoMarkTests {
    private func violation(suppressed: Bool = false, resolved: Bool = false) -> Violation {
        var violation = ViolationInspectorViewModelTestHelpers.createTestViolation(suppressed: suppressed)
        violation.resolvedAt = resolved ? .now : nil
        return violation
    }

    private func button(_ label: String, in view: some View) throws -> InspectableView<ViewType.Button> {
        try view.inspect().find(ViewType.Button.self) { button in
            (try? button.labelView().find(ViewType.Text.self).string()) == label
        }
    }

    /// The buttons of `labels` that `view` has.
    private func offered(_ labels: [String], in view: some View) -> [String] {
        labels.filter { (try? button($0, in: view)) != nil }
    }

    private func viewModel(with violations: [Violation]) async throws -> ViolationInspectorViewModel {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        storage.storedViolations = violations
        let viewModel = await ViolationInspectorViewModelTestHelpers.createViolationInspectorViewModel(
            violationStorage: storage
        )
        viewModel.showDockBadge = { _ in }
        try await viewModel.loadViolations(for: UUID())
        return viewModel
    }

    @Test("The detail panel offers to take off the marks a violation has", arguments: [true, false], [true, false])
    func detailPanel(suppressed: Bool, resolved: Bool) throws {
        var taps: [String] = []
        let view = ViolationDetailActionsView(
            violation: violation(suppressed: suppressed, resolved: resolved),
            showSuppressDialog: .constant(false),
            canSuppress: true,
            onUnsuppress: { taps.append("Unsuppress") },
            onResolve: { taps.append("Mark as Resolved") },
            onReopen: { taps.append("Reopen") }
        )

        let expected = [suppressed ? "Unsuppress" : "Suppress", resolved ? "Reopen" : "Mark as Resolved"]
        #expect(offered(["Suppress", "Unsuppress", "Reopen", "Mark as Resolved"], in: view) == expected)
        for label in expected where label != "Suppress" {
            try button(label, in: view).tap()
            #expect(taps.last == label)
        }
    }

    @Test("The Actions menu offers to take off a mark in the selection", arguments: [true, false], [true, false])
    func actionsMenu(suppressed: Bool, resolved: Bool) throws {
        var taps: [String] = []
        let menu = ViolationActionsMenu(
            selection: [violation(), violation(suppressed: suppressed, resolved: resolved)],
            canSuppress: true,
            onSuppress: {},
            onUnsuppress: { taps.append("Unsuppress Selected") },
            onResolve: {},
            onReopen: { taps.append("Reopen") }
        )

        let expected = (suppressed ? ["Unsuppress Selected"] : []) + (resolved ? ["Reopen"] : [])
        #expect(offered(["Unsuppress Selected", "Reopen"], in: menu) == expected)
        for label in expected { try button(label, in: menu).tap() }
        #expect(taps == expected)
    }

    @Test("Taking a mark off updates the list and the number in the Dock, and leaves other violations alone")
    func viewModelTakesMarksOff() async throws {
        let marked = [violation(suppressed: true), violation(resolved: true), violation(suppressed: true)]
        let viewModel = try await viewModel(with: marked + [violation()])
        var badges: [String?] = []
        viewModel.showDockBadge = { badges.append($0) }
        viewModel.selectedViolationIds = Set(marked.map(\.id))
        #expect(viewModel.selectedViolations.map(\.id) == marked.map(\.id))

        try await viewModel.unsuppressViolations([marked[0].id])
        try await viewModel.reopenViolations([marked[1].id])

        #expect(badges == ["2", "3"])
        #expect(viewModel.violations.map(\.isOpen) == [true, true, false, true])
        #expect(viewModel.violations[2].suppressionReason == marked[2].suppressionReason)
        #expect(viewModel.selectedViolationIds == [marked[2].id])

        viewModel.clearViolations()
        #expect(badges == ["2", "3", nil])
    }
}
