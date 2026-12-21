import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

/// The error SwiftLint adds, with no file, when a workspace's warnings reach its
/// `warning_threshold` (#171).
struct WorkspaceAnalyzerThresholdTests {
    /// SwiftLint 0.65.1's report for one `todo` under `warning_threshold: 1`, with the second
    /// entry's rule as given.
    private static func report(root: String, filelessRule: String = "warning_threshold") -> Data {
        Data("""
        [
          {
            "character" : 4,
            "file" : "\(root)/Sources/A.swift",
            "line" : 1,
            "reason" : "TODOs should be resolved (thing)",
            "rule_id" : "todo",
            "severity" : "Warning",
            "type" : "Todo"
          },
          {
            "character" : 0,
            "file" : null,
            "line" : 0,
            "reason" : "Number of warnings exceeded threshold of 1.",
            "rule_id" : "\(filelessRule)",
            "severity" : "Error",
            "type" : "Warning Threshold"
          }
        ]
        """.utf8)
    }

    @MainActor
    private func analyze(_ makeReport: (String) -> Data) async throws -> (result: AnalysisResult, stored: [Violation]) {
        let workspace = try await WorkspaceAnalyzerTestHelpers.createTempWorkspace()
        defer { WorkspaceAnalyzerTestHelpers.cleanupTempWorkspace(workspace) }
        let mockCLI = WorkspaceAnalyzerTestHelpers.createMockSwiftLintCLIActor()
        await WorkspaceAnalyzerTestHelpers.setupMockCLI(mockCLI, output: makeReport(workspace.path.path))
        let storage = WorkspaceAnalyzerTestHelpers.createMockViolationStorage()
        let analyzer = WorkspaceAnalyzer(swiftLintCLI: mockCLI, violationStorage: storage)
        let result = try await analyzer.analyze(workspace: workspace)
        return (result, storage.storedViolations)
    }

    @Test("the threshold error is the analysis's, not one of its violations")
    @MainActor
    func thresholdErrorIsReported() async throws {
        let (result, stored) = try await analyze { Self.report(root: $0) }

        #expect(result.warningThresholdError == "Number of warnings exceeded threshold of 1.")
        #expect(result.violations.map(\.ruleID) == ["todo"])
        #expect(stored.map(\.ruleID) == ["todo"])
        #expect(result.filesAnalyzed == 1)
    }

    @Test("without the threshold error, there is none", arguments: ["[]", ""])
    @MainActor
    func noThresholdError(output: String) async throws {
        let (result, _) = try await analyze { _ in Data(output.utf8) }

        #expect(result.warningThresholdError == nil)
    }

    @Test("another violation with no file isn't taken for the threshold error")
    @MainActor
    func otherFilelessViolation() async throws {
        let (result, _) = try await analyze { Self.report(root: $0, filelessRule: "other") }

        #expect(result.warningThresholdError == nil)
        #expect(result.violations.map(\.ruleID) == ["todo"])
    }

    @Test("a simulation's report leaves the threshold error out: it belongs to no rule under test")
    func simulationsIgnoreIt() throws {
        let violations = try LintReportDecoder.decode(
            Self.report(root: "/workspace"),
            workspacePath: URL(fileURLWithPath: "/workspace"),
            mapping: nil,
            ruleIds: nil
        )

        #expect(violations.map(\.ruleID) == ["todo"])
    }
}
