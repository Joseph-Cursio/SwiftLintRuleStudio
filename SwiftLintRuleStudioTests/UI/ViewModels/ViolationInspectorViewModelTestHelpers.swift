import Combine
import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore

@MainActor
final class MockWorkspaceAnalyzer: WorkspaceAnalyzerProtocol {
    var mockViolations: [Violation] = []
    var mockWarningThresholdError: String?
    var analyzeCallCount = 0
    var shouldFail = false
    /// What `analyze` throws, once `onAnalyze` is done.
    var error: (any Error)?
    var isAnalyzing = false
    var isAnalyzingPublisher: AnyPublisher<Bool, Never> { Just(false).eraseToAnyPublisher() }
    var progressPublisher: AnyPublisher<AnalysisProgress?, Never> { Just(nil).eraseToAnyPublisher() }
    var outcomePublisher: AnyPublisher<AnalysisOutcome, Never> { Empty().eraseToAnyPublisher() }
    /// Fires during `analyze`, letting a test simulate work that happens while an
    /// analysis is in flight (e.g. the user switching to another workspace).
    var onAnalyze: (@MainActor () async -> Void)?
    private let mockStorage: MockViolationStorageForViewModel

    init(mockStorage: MockViolationStorageForViewModel) {
        self.mockStorage = mockStorage
    }

    func analyzeUnlessRunning(workspace: Workspace, configPath: URL?) async throws -> AnalysisResult {
        try await analyze(workspace: workspace, configPath: configPath)
    }

    func analyze(workspace: Workspace, configPath _: URL?) async throws -> AnalysisResult {
        analyzeCallCount += 1

        if shouldFail {
            throw WorkspaceAnalyzerError.analysisFailed("Mock analysis failure")
        }

        if let error {
            await onAnalyze?()
            throw error
        }

        try mockStorage.storeViolations(mockViolations, for: workspace.id)
        mockStorage.recordAnalysis(of: workspace.id, at: .now)
        await onAnalyze?()

        return AnalysisResult(
            violations: mockViolations,
            filesAnalyzed: Set(mockViolations.map(\.filePath)).count,
            duration: 0.1,
            startedAt: Date.now,
            completedAt: Date.now,
            warningThresholdError: mockWarningThresholdError
        )
    }
}

// @unchecked Sendable: Test mock with controlled single-threaded access in tests
class MockViolationStorageForViewModel: ViolationStorageProtocol, @unchecked Sendable {
    var storedViolations: [Violation] = []
    var storedWorkspaceIds: [UUID] = []
    /// The workspaces an analysis has finished for.
    var analyzedWorkspaceIDs: Set<UUID> = []
    /// Fires at the start of `fetchViolations`, letting a test mutate state (e.g.
    /// the view model's selection) during a repaint-from-storage.
    var onFetch: (() -> Void)?

    func storeViolations(_ violations: [Violation], for workspaceId: UUID) throws {
        storedViolations.append(contentsOf: violations)
        storedWorkspaceIds.append(workspaceId)
    }

    func fetchViolations(filter: ViolationFilter, workspaceId _: UUID?) throws -> [Violation] {
        onFetch?()
        var filtered = storedViolations

        if let ruleIDs = filter.ruleIDs {
            filtered = filtered.filter { ruleIDs.contains($0.ruleID) }
        }

        if let severities = filter.severities {
            filtered = filtered.filter { severities.contains($0.severity) }
        }

        switch filter.suppression {
        case .any:
            break

        case .suppressedOnly:
            filtered = filtered.filter(\.suppressed)

        case .unsuppressedOnly:
            filtered = filtered.filter { !$0.suppressed }
        }

        if filter.onlyOpen {
            filtered = filtered.filter(\.isOpen)
        }

        if let filePaths = filter.filePaths {
            filtered = filtered.filter { filePaths.contains($0.filePath) }
        }

        return filtered
    }

    func recordAnalysis(of workspaceId: UUID, at _: Date) {
        analyzedWorkspaceIDs.insert(workspaceId)
    }

    /// Like the real storage, takes any stored violation as a sign of an analysis.
    func hasAnalysis(of workspaceId: UUID) -> Bool {
        analyzedWorkspaceIDs.contains(workspaceId) || !storedViolations.isEmpty
    }

    func suppressViolations(_ violationIds: [UUID], reason: String) throws {
        for (index, violation) in storedViolations.enumerated() where violationIds.contains(violation.id) {
            storedViolations[index] = Violation(
                ruleID: violation.ruleID,
                filePath: violation.filePath,
                line: violation.line,
                severity: violation.severity,
                message: violation.message,
                id: violation.id,
                column: violation.column,
                detectedAt: violation.detectedAt,
                resolvedAt: violation.resolvedAt,
                suppressed: true,
                suppressionReason: reason
            )
        }
    }

    func resolveViolations(_ violationIds: [UUID]) throws {
        for (index, violation) in storedViolations.enumerated() where violationIds.contains(violation.id) {
            storedViolations[index] = Violation(
                ruleID: violation.ruleID,
                filePath: violation.filePath,
                line: violation.line,
                severity: violation.severity,
                message: violation.message,
                id: violation.id,
                column: violation.column,
                detectedAt: violation.detectedAt,
                resolvedAt: Date.now,
                suppressed: violation.suppressed,
                suppressionReason: violation.suppressionReason
            )
        }
    }

    func unsuppressViolations(_ violationIds: [UUID]) throws {
        for index in storedViolations.indices where violationIds.contains(storedViolations[index].id) {
            storedViolations[index].suppressed = false
            storedViolations[index].suppressionReason = nil
        }
    }

    func reopenViolations(_ violationIds: [UUID]) throws {
        for index in storedViolations.indices where violationIds.contains(storedViolations[index].id) {
            storedViolations[index].resolvedAt = nil
        }
    }

    func deleteViolations(for _: UUID) throws {
        storedViolations.removeAll()
    }

    func getViolationCount(filter: ViolationFilter, workspaceId: UUID?) throws -> Int {
        let violations = try fetchViolations(filter: filter, workspaceId: workspaceId)
        return violations.count
    }
}

enum ViolationInspectorViewModelTestHelpers {
    @MainActor
    static func createViolationInspectorViewModel(
        violationStorage: ViolationStorageProtocol,
        workspaceAnalyzer: (any WorkspaceAnalyzerProtocol)? = nil
    ) async -> ViolationInspectorViewModel {
        await MainActor.run {
            ViolationInspectorViewModel(violationStorage: violationStorage, workspaceAnalyzer: workspaceAnalyzer)
        }
    }

    @MainActor
    static func createMockViolationStorage() -> MockViolationStorageForViewModel {
        MockViolationStorageForViewModel()
    }

    static func createTestViolation(
        id: UUID = UUID(),
        ruleID: String = "test_rule",
        filePath: String = "Test.swift",
        line: Int = 10,
        severity: Severity = .warning,
        message: String = "Test violation",
        detectedAt: Date = Date.now,
        suppressed: Bool = false
    ) -> Violation {
        Violation(
            ruleID: ruleID,
            filePath: filePath,
            line: line,
            severity: severity,
            message: message,
            id: id,
            detectedAt: detectedAt,
            suppressed: suppressed
        )
    }
}
