//
//  AutomaticAnalysisTests.swift
//  SwiftLintRuleStudioTests
//
//  SwiftLint runs when a workspace is opened and after the app changes its configuration (issue #390).
//

import Foundation
import LintStudioCore
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct AutomaticAnalysisTests {
    private let swiftLint = SteppedSwiftLint()
    private let storage = WorkspaceAnalyzerTestHelpers.createMockViolationStorage()
    private let notifications = NotificationCenter()
    private let manager: WorkspaceManager
    private let analyzer: WorkspaceAnalyzer
    private let automatic: AutomaticAnalysis

    init() {
        manager = WorkspaceManager.createForTesting(testName: "automatic-\(UUID().uuidString)")
        analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint, violationStorage: storage, fileTracker: FileTracker.createForTesting()
        )
        automatic = AutomaticAnalysis(analyzer: analyzer, workspaceManager: manager, notifications: notifications)
    }

    private func makeProject() throws -> URL {
        let folder = TestTempDirectory.make("automatic")
        try "let value = 1\n".write(to: folder.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)
        try save("disabled_rules:\n  - todo\n", in: folder)
        return folder
    }

    private func save(_ config: String, in folder: URL) throws {
        try config.write(to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
    }

    /// Opens a project and lets its first analysis finish.
    private func openAnalyzedProject() async throws -> URL {
        let folder = try makeProject()
        try manager.openWorkspace(at: folder)
        try await swiftLint.waitForLints(1)
        await swiftLint.finishLint()
        await waitUntil(.idle)
        return folder
    }

    private func waitUntil(_ state: AutomaticAnalysis.State, sourceLocation: SourceLocation = #_sourceLocation) async {
        let deadline = ContinuousClock.now + .seconds(10)
        while automatic.state != state, ContinuousClock.now < deadline { await Task.yield() }
        #expect(automatic.state == state, sourceLocation: sourceLocation)
    }

    @Test("opening a workspace analyzes it, and says so at once")
    func opening() async throws {
        automatic.start()
        try manager.openWorkspace(at: makeProject())
        #expect(automatic.state == .running)
        try await swiftLint.waitForLints(1)
        #expect(automatic.state == .running)
        await swiftLint.finishLint(reporting: "force_cast")
        await waitUntil(.idle)

        #expect(storage.storedViolations.map(\.ruleID) == ["force_cast"])
    }

    @Test("a saved and a restored configuration are analyzed", arguments: [true, false])
    func change(isSave: Bool) async throws {
        let change: Notification.Name = isSave ? .ruleConfigurationDidChange : .configurationDidRestore
        automatic.start()
        let folder = try await openAnalyzedProject()

        try save("opt_in_rules:\n  - empty_count\n", in: folder)
        notifications.post(name: change, object: nil)
        #expect(automatic.state == .running, "the old counts are out of date from here on")
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint(reporting: "empty_count")
        await waitUntil(.idle)

        #expect(storage.storedViolations.map(\.ruleID) == ["empty_count"])
    }

    @Test("a change during an analysis starts it over, so that the results are for the new settings")
    func changeWhileRunning() async throws {
        automatic.start()
        let folder = try makeProject()
        try manager.openWorkspace(at: folder)
        try await swiftLint.waitForLints(1)

        try save("opt_in_rules:\n  - empty_count\n", in: folder)
        notifications.post(name: .ruleConfigurationDidChange, object: nil)
        try await swiftLint.waitForLints(2)
        #expect(automatic.state == .running)
        await swiftLint.finishLint(reporting: "empty_count")
        await waitUntil(.idle)

        #expect(storage.storedViolations.map(\.ruleID) == ["empty_count"])
    }

    @Test("a failure is kept until an analysis succeeds, whoever starts that one")
    func failure() async throws {
        automatic.start()
        _ = try await openAnalyzedProject()
        notifications.post(name: .ruleConfigurationDidChange, object: nil)
        try await swiftLint.waitForLints(2)
        await swiftLint.failLint()
        await waitUntil(.failed("Analysis failed: \(SteppedSwiftLint.Failure().localizedDescription)"))

        let workspace = try #require(manager.currentWorkspace)
        let refresh = Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
        try await swiftLint.waitForLints(3)
        #expect(automatic.state == .running)
        await swiftLint.finishLint()
        _ = try await refresh.value
        #expect(automatic.state == .idle)
    }

    @Test("the last workspace's failure isn't the next one's")
    func failureOfTheLastWorkspace() async throws {
        automatic.start()
        try manager.openWorkspace(at: makeProject())
        try await swiftLint.waitForLints(1)
        await swiftLint.failLint()
        await waitUntil(.failed("Analysis failed: \(SteppedSwiftLint.Failure().localizedDescription)"))

        try manager.openWorkspace(at: makeProject())
        try await swiftLint.waitForLints(2)
        analyzer.cancelAnalysis()
        await waitUntil(.idle)
    }

    @Test("with no workspace open, a change starts nothing")
    func noWorkspace() async {
        automatic.start()
        notifications.post(name: .ruleConfigurationDidChange, object: nil)
        for _ in 0..<20 { await Task.yield() }

        #expect(automatic.state == .idle)
        #expect(await swiftLint.lintCount == 0)
    }

    @Test("it starts nothing until it is told to, and then one analysis for each change")
    func start() async throws {
        let folder = try makeProject()
        try manager.openWorkspace(at: folder)
        notifications.post(name: .ruleConfigurationDidChange, object: nil)
        for _ in 0..<20 { await Task.yield() }
        #expect(await swiftLint.lintCount == 0)

        automatic.start()
        automatic.start()
        notifications.post(name: .ruleConfigurationDidChange, object: nil)
        try await swiftLint.waitForLints(1)
        await swiftLint.finishLint()
        await waitUntil(.idle)
        #expect(await swiftLint.lintCount == 1)
    }

    @Test("a change posted off the main thread counts too")
    func postedElsewhere() async throws {
        automatic.start()
        _ = try await openAnalyzedProject()
        let change = Notification.Name.ruleConfigurationDidChange
        await Task.detached { [notifications] in notifications.post(name: change, object: nil) }.value
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint()
        await waitUntil(.idle)
    }
}
