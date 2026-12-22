//
//  RuleBrowserListRowsTests.swift
//  SwiftLintRuleStudioTests
//
//  The rule list shows rows that never move, whichever way it selects them
//

@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing

@MainActor
struct RuleBrowserListRowsTests {
    /// A list of the rules themselves would look the same, and crash now and then when a rule changes places
    /// (issue #232). ViewInspector doesn't give a row's identity, but the body's type names what each
    /// `ForEach` goes through, for the lists of both modes at once.
    @Test("both of the rule lists go through rows that never move")
    func listsUseUnmovingRows() {
        let viewModel = RuleBrowserViewModel(ruleRegistry: DependencyContainer.createForTesting().ruleRegistry)
        let view = RuleBrowserListView(viewModel: viewModel, selectedRuleId: .constant(nil))

        let body = String(reflecting: type(of: view.body))
        let lists = body.components(separatedBy: "SwiftUI.ForEach<").dropFirst()
        #expect(lists.count == 2)
        for list in lists {
            #expect(list.hasPrefix("Swift.Array<SwiftLintRuleStudio.UnmovingRow<"))
        }
    }
}
