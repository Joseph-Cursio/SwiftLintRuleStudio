import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

/// Which analysis Violations reports on, when one fails, is superseded or overtaken by a newer one (issue #393).
@MainActor
struct ViolationInspectorAnalysisOutcomeTests {
    private let workspace = Workspace(path: TestTempDirectory.make("analysis-outcome"))
    private let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
    private let analyzer: MockWorkspaceAnalyzer
    private let viewModel: ViolationInspectorViewModel
    private let failure = WorkspaceAnalyzerError.analysisFailed("No disk space")
    private let failureShown = ViolationListProblem.analysisFailed("Analysis failed: No disk space")

    init() {
        analyzer = MockWorkspaceAnalyzer(mockStorage: storage)
        viewModel = ViolationInspectorViewModel(violationStorage: storage, workspaceAnalyzer: analyzer)
        viewModel.showDockBadge = { _ in }
        viewModel.announceAnalysis = { _ in }
    }

    private func analyze(isRefresh: Bool) async throws {
        if isRefresh {
            try await viewModel.refreshViolations()
        } else {
            try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        }
    }

    @Test("a superseded analysis reports nothing and leaves an earlier problem", arguments: [true, false])
    func superseded(isRefresh: Bool) async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        analyzer.error = CancellationError()
        try? await analyze(isRefresh: isRefresh)
        #expect(viewModel.problem == nil)

        analyzer.error = failure
        try? await analyze(isRefresh: isRefresh)
        analyzer.error = CancellationError()
        try? await analyze(isRefresh: isRefresh)
        #expect(viewModel.problem == failureShown)
    }

    @Test("a failure for a workspace that was left isn't reported on the next one", arguments: [true, false])
    func workspaceLeft(isRefresh: Bool) async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        analyzer.error = failure
        analyzer.onAnalyze = { [viewModel] in viewModel.workspaceId = UUID() }

        try? await analyze(isRefresh: isRefresh)

        #expect(viewModel.problem == nil)
    }

    @Test("an older analysis that ends last doesn't take away the failure of a newer one")
    func olderEndsLast() async throws {
        var announcements = 0
        viewModel.announceAnalysis = { _ in announcements += 1 }
        analyzer.onAnalyze = { [viewModel, analyzer, failure] in
            analyzer.onAnalyze = nil
            analyzer.error = failure
            try? await viewModel.refreshViolations()
        }

        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)

        #expect(viewModel.problem == failureShown)
        #expect(announcements == 0)
    }

    @Test("a refresh that fails after it stored its violations lists those, so that a mark is saved")
    func failsOnceStored() async throws {
        analyzer.mockViolations = [ViolationInspectorViewModelTestHelpers.createTestViolation()]
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        let stored = ViolationInspectorViewModelTestHelpers.createTestViolation()
        analyzer.error = failure
        analyzer.onAnalyze = { [storage] in storage.storedViolations = [stored] }

        await #expect(throws: WorkspaceAnalyzerError.self) { try await viewModel.refreshViolations() }

        #expect(viewModel.problem == failureShown)
        #expect(viewModel.violations.map(\.id) == [stored.id])
    }

    @Test("only an analysis that succeeded is announced", arguments: [true, false])
    func announcement(isRefresh: Bool) async throws {
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        var announcements = 0
        viewModel.announceAnalysis = { _ in announcements += 1 }

        for error in [failure, CancellationError()] as [any Error] {
            analyzer.error = error
            try? await analyze(isRefresh: isRefresh)
        }
        #expect(announcements == 0)

        analyzer.error = nil
        try await analyze(isRefresh: isRefresh)
        #expect(announcements == 1)
    }

    @Test("the reason leaves out SwiftLint's line for each file, and keeps its error")
    func reason() {
        let files = (1...14).map { "Linting 'f \($0).swift' (\($0)/14)" }
        let output = ["Analysis failed: swiftlint failed: Linting Swift files in current working directory"]
            + files + ["Error: The file “x.json” doesn’t exist."]

        #expect(
            ViolationListProblem.analysisFailed(output.joined(separator: "\n")).reason
                == "Analysis failed: swiftlint failed: \nError: The file “x.json” doesn’t exist."
        )
        let onlyProgress = "Linting 'a.swift' (1/1)"
        #expect(ViolationListProblem.analysisFailed(onlyProgress).reason == onlyProgress)
    }
}
