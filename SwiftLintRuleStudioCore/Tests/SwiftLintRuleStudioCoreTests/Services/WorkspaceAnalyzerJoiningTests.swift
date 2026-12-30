//
//  WorkspaceAnalyzerJoiningTests.swift
//  SwiftLintRuleStudioTests
//
//  Asking for an analysis while one is running waits for that one (issue #402), unless the settings changed since.
//

import Combine
import Foundation
import LintStudioCore
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct WorkspaceAnalyzerJoiningTests {
    private let folder = TestTempDirectory.make("joining")
    private let swiftLint = SteppedSwiftLint()
    private let storage = WorkspaceAnalyzerTestHelpers.createMockViolationStorage()
    private let analyzer: WorkspaceAnalyzer
    private let workspace: Workspace

    init() throws {
        analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint, violationStorage: storage, fileTracker: FileTracker.createForTesting()
        )
        workspace = Workspace(path: folder)
        try write("parent_config: shared.yml\n", to: ".swiftlint.yml")
        try write("disabled_rules:\n  - todo\n", to: "shared.yml")
    }

    private func write(_ text: String, to name: String) throws {
        try text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private func startAnalysis() async throws -> Task<AnalysisResult, any Error> {
        let analysis = Task { try await analyzer.analyze(workspace: workspace, configPath: workspace.configPath) }
        try await swiftLint.waitForLints(1)
        return analysis
    }

    /// Asks for an analysis and lets the request get as far as it can without a lint finishing.
    private func ask(for workspace: Workspace) async -> Task<AnalysisResult, any Error> {
        let request = Task {
            try await analyzer.analyzeUnlessRunning(workspace: workspace, configPath: workspace.configPath)
        }
        for _ in 0..<20 { await Task.yield() }
        return request
    }

    @Test("with the same settings, the running analysis's result is the answer, from one lint")
    func joins() async throws {
        let first = try await startAnalysis()
        let second = await ask(for: workspace)
        await swiftLint.finishLint(reporting: "todo")

        #expect(try await first.value.violations.map(\.ruleID) == ["todo"])
        #expect(try await second.value.violations.map(\.id) == first.value.violations.map(\.id))
        #expect(await swiftLint.lintCount == 1)
    }

    @Test("a failure of the running analysis is the answer too")
    func joinsFailure() async throws {
        let first = try await startAnalysis()
        let second = await ask(for: workspace)
        await swiftLint.failLint()

        await #expect(throws: WorkspaceAnalyzerError.self) { try await first.value }
        await #expect(throws: WorkspaceAnalyzerError.self) { try await second.value }
        #expect(await swiftLint.lintCount == 1)
    }

    @Test(
        "settings that changed since get a new analysis, also in a file that the root one pulls in",
        arguments: [".swiftlint.yml", "shared.yml"]
    )
    func changedSettings(file: String) async throws {
        let first = try await startAnalysis()
        try write("disabled_rules:\n  - force_cast\n", to: file)
        let second = await ask(for: workspace)
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint(reporting: "todo")

        await #expect(throws: CancellationError.self) { try await first.value }
        #expect(try await second.value.violations.map(\.ruleID) == ["todo"])
    }

    @Test("so does a configuration that is created, or removed", arguments: [true, false])
    func configurationComesOrGoes(isCreated: Bool) async throws {
        let config = folder.appendingPathComponent(".swiftlint.yml")
        if isCreated { try FileManager.default.removeItem(at: config) }
        let first = try await startAnalysis()
        if isCreated {
            try write("disabled_rules:\n  - todo\n", to: ".swiftlint.yml")
        } else {
            try FileManager.default.removeItem(at: config)
        }
        let second = await ask(for: workspace)
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint()

        await #expect(throws: CancellationError.self) { try await first.value }
        _ = try await second.value
    }

    /// SwiftLint fetches the file and leaves a copy in the workspace while it lints.
    @Test("the copy of a remote config that SwiftLint makes meanwhile isn't a change")
    func remoteCopy() async throws {
        let address = "https://example.com/shared.yml"
        try write("parent_config: \(address)\n", to: ".swiftlint.yml")
        let first = try await startAnalysis()
        let copy = RemoteConfigCache.url(for: address, in: folder)
        try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "disabled_rules:\n  - todo\n".write(to: copy, atomically: true, encoding: .utf8)
        let second = await ask(for: workspace)
        await swiftLint.finishLint()

        _ = try await (first.value, second.value)
        #expect(await swiftLint.lintCount == 1)
    }

    @Test("another workspace gets its own analysis")
    func otherWorkspace() async throws {
        let other = Workspace(path: TestTempDirectory.make("joining-other"))
        let first = try await startAnalysis()
        let second = await ask(for: other)
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint()

        await #expect(throws: CancellationError.self) { try await first.value }
        _ = try await second.value
    }

    @Test("with nothing running, it analyzes")
    func nothingRunning() async throws {
        for lints in 1...2 {
            let analysis = await ask(for: workspace)
            try await swiftLint.waitForLints(lints)
            await swiftLint.finishLint()
            _ = try await analysis.value
        }
    }

    /// The analysis's caller hears of its end a moment after everyone else does.
    @Test("one that has just ended isn't joined")
    func justEnded() async throws {
        var asked: Task<AnalysisResult, any Error>?
        let watch = analyzer.outcomePublisher.first().sink { [analyzer, workspace] _ in
            asked = Task { try await analyzer.analyzeUnlessRunning(workspace: workspace, configPath: nil) }
        }
        let first = try await startAnalysis()
        await swiftLint.finishLint()
        _ = try await first.value
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint(reporting: "todo")

        #expect(try await asked?.value.violations.map(\.ruleID) == ["todo"])
        withExtendedLifetime(watch) { /* It is subscribed until here. */ }
    }

    @Test("one whose caller gave up isn't joined either")
    func givenUp() async throws {
        let first = try await startAnalysis()
        first.cancel()
        let second = Task { try await analyzer.analyzeUnlessRunning(workspace: workspace, configPath: nil) }
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint(reporting: "todo")

        #expect(try await second.value.violations.map(\.ruleID) == ["todo"])
    }

    @Test("analyzing without that condition always starts over")
    func startsOver() async throws {
        let first = try await startAnalysis()
        let second = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint()

        await #expect(throws: CancellationError.self) { try await first.value }
        _ = try await second.value
    }

    @Test("a caller that gives up waiting leaves the analysis to the others")
    func joinerCancelled() async throws {
        let first = try await startAnalysis()
        let second = await ask(for: workspace)
        second.cancel()
        await swiftLint.finishLint(reporting: "todo")

        #expect(try await first.value.violations.count == 1)
    }

    @Test("each analysis that ran to its end is published once, with its workspace, and no superseded one")
    func outcomes() async throws {
        var published: [AnalysisOutcome] = []
        let watch = analyzer.outcomePublisher.sink { published.append($0) }
        let superseded = try await startAnalysis()
        let failing = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        try await swiftLint.waitForLints(2)
        await swiftLint.failLint()
        _ = await (superseded.result, failing.result)
        let succeeding = await ask(for: workspace)
        try await swiftLint.waitForLints(3)
        await swiftLint.finishLint(reporting: "todo")
        _ = try await succeeding.value

        #expect(published.map(\.workspaceID) == [workspace.id, workspace.id])
        #expect(throws: WorkspaceAnalyzerError.self) { try published.first?.result.get() }
        #expect(try published.last?.result.get().violations.count == 1)
        withExtendedLifetime(watch) { /* It is subscribed until here. */ }
    }
}
