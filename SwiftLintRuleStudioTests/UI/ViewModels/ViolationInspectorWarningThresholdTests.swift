import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

/// When the inspector holds the error for a workspace that reaches `warning_threshold` (#171).
@MainActor
struct ViolationInspectorWarningThresholdTests {
    private static let message = "Number of warnings exceeded threshold of 1."

    private let analyzer: MockWorkspaceAnalyzer
    private let viewModel: ViolationInspectorViewModel
    private let workspace = Workspace(path: TestTempDirectory.make("threshold-workspace"))

    init() {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        analyzer = MockWorkspaceAnalyzer(mockStorage: storage)
        analyzer.mockWarningThresholdError = Self.message
        viewModel = ViolationInspectorViewModel(violationStorage: storage, workspaceAnalyzer: analyzer)
    }

    @Test("a load shows the analysis's threshold error, and a refresh without one clears it")
    func refreshClearsIt() async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        #expect(viewModel.warningThresholdError == Self.message)

        analyzer.mockWarningThresholdError = nil
        try await viewModel.refreshViolations()
        #expect(viewModel.warningThresholdError == nil)
    }

    @Test("a refresh that reaches the threshold shows it")
    func refreshShowsIt() async throws {
        analyzer.mockWarningThresholdError = nil
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        #expect(viewModel.warningThresholdError == nil)

        analyzer.mockWarningThresholdError = Self.message
        try await viewModel.refreshViolations()
        #expect(viewModel.warningThresholdError == Self.message)
    }

    /// The violations shown are still the last analysis's, so its error stays with them.
    @Test("a failed analysis of the same workspace keeps it")
    func failedAnalysisKeepsIt() async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        analyzer.shouldFail = true
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)

        #expect(viewModel.warningThresholdError == Self.message)
    }

    @Test("another workspace doesn't inherit it, even when its analysis fails")
    func otherWorkspaceDoesNotInheritIt() async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        analyzer.shouldFail = true
        let other = Workspace(path: TestTempDirectory.make("threshold-other"))
        try await viewModel.loadViolations(for: other.id, workspace: other)

        #expect(viewModel.warningThresholdError == nil)
    }

    @Test("a load superseded by another workspace's doesn't set it")
    func supersededLoadDoesNotSetIt() async throws {
        let newerWorkspaceID = UUID()
        analyzer.onAnalyze = { [viewModel] in viewModel.workspaceId = newerWorkspaceID }
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)

        #expect(viewModel.warningThresholdError == nil)
    }

    @Test("closing the workspace clears it")
    func closingClearsIt() async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        viewModel.clearViolations()

        #expect(viewModel.warningThresholdError == nil)
    }
}
