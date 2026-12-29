//
//  ViolationSuppressCapabilityTests.swift
//  SwiftLintRuleStudioTests
//
//  Where an edition can't suppress violations, the inspector doesn't mention it
//

@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct ViolationSuppressCapabilityTests {
    private func shows(_ text: String, in view: some View) -> Bool {
        (try? view.inspect().find(text: text)) != nil
    }

    @Test("The detail panel offers Suppress only where the edition has it, and Mark as Resolved always")
    func detailPanel() async {
        let violation = await ViolationDetailViewTestHelpers.makeTestViolation()
        func actions(canSuppress: Bool) -> ViolationDetailActionsView {
            ViolationDetailActionsView(
                violation: violation,
                showSuppressDialog: .constant(false),
                canSuppress: canSuppress,
                onUnsuppress: {},
                onResolve: {},
                onReopen: {}
            )
        }

        #expect(shows("Suppress", in: actions(canSuppress: true)))
        #expect(!shows("Suppress", in: actions(canSuppress: false)))
        #expect(shows("Mark as Resolved", in: actions(canSuppress: false)))
    }

    @Test("The Suppress dialog says that the mark is temporary, and that neither the code nor SwiftLint changes")
    func dialogExplainsTheMark() throws {
        let dialog = SuppressViolationDialog(reason: .constant(""), onSuppress: { _ in }, onCancel: {})

        let texts = try dialog.inspect().findAll(ViewType.Text.self).map { try $0.string() }.joined(separator: "\n")
        #expect(texts.contains("temporary mark"))
        #expect(texts.contains("until you click Unsuppress"))
        #expect(texts.contains("Your code doesn't change, and SwiftLint still reports the violation."))
    }

    @Test("The Actions menu offers Suppress only where the edition has it, and Mark as Resolved always")
    func actionsMenu() {
        func menu(canSuppress: Bool) -> ViolationActionsMenu {
            ViolationActionsMenu(
                selection: [],
                canSuppress: canSuppress,
                onSuppress: {},
                onUnsuppress: {},
                onResolve: {},
                onReopen: {}
            )
        }
        let with = menu(canSuppress: true)
        let without = menu(canSuppress: false)

        #expect(shows("Suppress Selected", in: with))
        #expect(!shows("Suppress Selected", in: without))
        #expect(shows("Mark as Resolved", in: without))
    }

    @Test("The summary counts suppressed violations only where the edition has Suppress")
    func summaryCards() {
        let storage = DependencyContainer.createForTesting().violationStorage
        let viewModel = ViolationInspectorViewModel(violationStorage: storage)
        let without = ViolationListPane(viewModel: viewModel, showsSuppressedCount: false)

        #expect(shows("SUPPRESSED", in: ViolationListPane(viewModel: viewModel, showsSuppressedCount: true)))
        #expect(!shows("SUPPRESSED", in: without))
        #expect(shows("TOTAL", in: without))
    }
}
