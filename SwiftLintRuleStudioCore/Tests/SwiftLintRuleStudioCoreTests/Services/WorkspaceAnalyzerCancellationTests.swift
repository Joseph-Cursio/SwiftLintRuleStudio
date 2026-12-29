//
//  WorkspaceAnalyzerCancellationTests.swift
//  SwiftLintRuleStudioTests
//
//  Regression for P3: analyze() stored its violations even after being superseded
//  (cancelled) by a newer run, because the task body never checked cancellation
//  before storeViolations — so a stale run overwrote the newer run's results.
//

import Foundation
import LintStudioCore
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

/// A one-shot gate: signals when a worker enters `wait()`, then blocks it until
/// `release()`. Deterministic — no sleeps.
private actor AnalysisGate {
    private var entered = false
    private var enteredContinuation: CheckedContinuation<Void, Never>?
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    func wait() async {
        entered = true
        enteredContinuation?.resume()
        enteredContinuation = nil
        await withCheckedContinuation { releaseContinuation = $0 }
    }

    func awaitEntered() async {
        if entered { return }
        await withCheckedContinuation { enteredContinuation = $0 }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

@MainActor
struct WorkspaceAnalyzerCancellationTests {
    @Test("A superseded (cancelled) analysis does not store its violations")
    func cancelledAnalysisDoesNotStore() async throws {
        let storage = WorkspaceAnalyzerTestHelpers.createMockViolationStorage()
        let mockCLI = MockSwiftLintCLIActor()
        let gate = AnalysisGate()
        // Real violations — so a run that (buggily) stored after cancellation would
        // leave non-empty data, distinguishing the fix from "stored nothing anyway".
        let json = #"[{"file":"A.swift","line":1,"character":1,"severity":"warning","rule_id":"rule","reason":"m"}]"#
        await mockCLI.setLintCommandHandler { @Sendable _, _ in
            await gate.wait()
            return Data(json.utf8)
        }

        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: mockCLI,
            violationStorage: storage,
            fileTracker: FileTracker.createForTesting()
        )
        let workspace = Workspace(
            path: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        )

        let analyzeTask = Task { try await analyzer.analyze(workspace: workspace) }
        await gate.awaitEntered()      // the analysis reached the lint call
        analyzer.cancelAnalysis()      // a newer run supersedes it
        await gate.release()           // let the lint call return its violations
        _ = try? await analyzeTask.value  // wait for the superseded run to finish

        #expect(storage.storedViolations.isEmpty, "a cancelled analysis must not overwrite storage")
    }

    @Test("The latest of three analyses cancels the second, after the second cancelled the first")
    func latestOfThreeCancelsTheSecond() async throws {
        let workspace = try await WorkspaceAnalyzerTestHelpers.createTempWorkspace()
        defer { WorkspaceAnalyzerTestHelpers.cleanupTempWorkspace(workspace) }
        let swiftLint = WorkspaceAnalyzerTestHelpers.createMockSwiftLintCLIActor()
        let (lints, lintStarted) = AsyncStream.makeStream(of: Void.self)
        // The first two lints go on until they are cancelled.
        await swiftLint.setLintCommandHandler { _, _ in
            lintStarted.yield()
            try await Task.sleep(for: .seconds(300))
            return Data("[]".utf8)
        }
        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint,
            violationStorage: WorkspaceAnalyzerTestHelpers.createMockViolationStorage(),
            fileTracker: FileTracker.createForTesting()
        )
        var started = lints.makeAsyncIterator()

        let first = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        await started.next()
        let second = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        await started.next()
        await #expect(throws: CancellationError.self) { try await first.value }
        #expect(analyzer.isAnalyzing)

        await swiftLint.setLintCommandHandler { _, _ in Data("[]".utf8) }
        _ = try await analyzer.analyze(workspace: workspace, configPath: nil)
        #expect(!analyzer.isAnalyzing)
        await #expect(throws: CancellationError.self) { try await second.value }
    }

    @Test("A superseded analysis that ends with its own error stays silent, and the newer one goes on")
    func supersededRunFails() async throws {
        let workspace = try await WorkspaceAnalyzerTestHelpers.createTempWorkspace()
        defer { WorkspaceAnalyzerTestHelpers.cleanupTempWorkspace(workspace) }
        let swiftLint = WorkspaceAnalyzerTestHelpers.createMockSwiftLintCLIActor()
        let olderGate = AnalysisGate()
        let newerGate = AnalysisGate()
        // In-process, a superseded lint can't be stopped, and fails as it would have.
        await swiftLint.setLintCommandHandler { _, _ in
            await olderGate.wait()
            throw SwiftLintError.executionFailed(message: "No lintable files found")
        }
        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint,
            violationStorage: WorkspaceAnalyzerTestHelpers.createMockViolationStorage(),
            fileTracker: FileTracker.createForTesting()
        )

        let older = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        await olderGate.awaitEntered()
        await swiftLint.setLintCommandHandler { _, _ in
            await newerGate.wait()
            return Data("[]".utf8)
        }
        let newer = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        await newerGate.awaitEntered()
        await olderGate.release()

        await #expect(throws: CancellationError.self) { try await older.value }
        #expect(analyzer.isAnalyzing)
        await newerGate.release()
        _ = try await newer.value
        #expect(!analyzer.isAnalyzing)
    }

    @Test("An analysis that its caller cancels isn't left running")
    func callerCancels() async throws {
        let workspace = try await WorkspaceAnalyzerTestHelpers.createTempWorkspace()
        defer { WorkspaceAnalyzerTestHelpers.cleanupTempWorkspace(workspace) }
        let swiftLint = WorkspaceAnalyzerTestHelpers.createMockSwiftLintCLIActor()
        let gate = AnalysisGate()
        await swiftLint.setLintCommandHandler { _, _ in
            await gate.wait()
            throw SwiftLintError.executionFailed(message: "No lintable files found")
        }
        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint,
            violationStorage: WorkspaceAnalyzerTestHelpers.createMockViolationStorage(),
            fileTracker: FileTracker.createForTesting()
        )

        let analysis = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        await gate.awaitEntered()
        analysis.cancel()
        await gate.release()

        await #expect(throws: CancellationError.self) { try await analysis.value }
        #expect(!analyzer.isAnalyzing)
        #expect(analyzer.currentProgress == nil)
    }
}
