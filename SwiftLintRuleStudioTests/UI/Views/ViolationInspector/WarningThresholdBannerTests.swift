import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

/// The banner for a workspace that reaches `warning_threshold`, and when the list shows it (#171).
@MainActor
struct WarningThresholdBannerTests {
    private static let message = "Number of warnings exceeded threshold of 1."

    /// Whether the inspector's left pane, over an empty list, shows the banner.
    private func paneShowsBanner(error: String?, isAnalyzing: Bool = false) -> Bool {
        let viewModel = ViolationInspectorViewModel(
            violationStorage: ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        )
        viewModel.warningThresholdError = error
        viewModel.isAnalyzing = isAnalyzing
        let pane = ViolationListPane(viewModel: viewModel, showsSuppressedCount: true)
        return (try? pane.inspect().find(WarningThresholdBanner.self)) != nil
    }

    @Test("the banner gives SwiftLint's message and says the lint fails")
    func showsMessage() throws {
        let texts = try WarningThresholdBanner(message: Self.message).inspect()
            .findAll(ViewType.Text.self)
            .compactMap { try? $0.string() }

        #expect(texts.contains("SwiftLint fails this workspace"))
        #expect(texts.contains { $0.hasPrefix(Self.message) })
    }

    @Test("the pane shows the banner only once an analysis has reached the threshold")
    func paneShowsBannerWhenReached() {
        #expect(paneShowsBanner(error: Self.message))
        #expect(!paneShowsBanner(error: nil))
        #expect(!paneShowsBanner(error: Self.message, isAnalyzing: true))
    }
}
