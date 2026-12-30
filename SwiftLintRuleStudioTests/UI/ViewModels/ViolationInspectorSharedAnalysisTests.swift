import Foundation
import LintStudioCore
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

/// Violations when it isn't alone in starting analyses: the app starts them too, and Explorer can have two windows
/// (issues #390, #397 and #402).
@MainActor
struct ViolationInspectorSharedAnalysisTests {
    private let workspace = Workspace(path: TestTempDirectory.make("shared-analysis"))
    private let swiftLint = SteppedSwiftLint()
    private let storage: ViolationStorageActor
    private let analyzer: WorkspaceAnalyzer

    init() throws {
        storage = try ViolationStorageActor(useInMemory: true)
        analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint, violationStorage: storage, fileTracker: FileTracker.createForTesting()
        )
    }

    private let failureShown = ViolationListProblem.analysisFailed(
        "Analysis failed: \(SteppedSwiftLint.Failure().localizedDescription)"
    )

    private func makeWindow(announce: @escaping (String) -> Void = { _ in }) -> ViolationInspectorViewModel {
        let window = ViolationInspectorViewModel(violationStorage: storage, workspaceAnalyzer: analyzer)
        window.showDockBadge = { _ in }
        window.announceAnalysis = { announce($0) }
        return window
    }

    /// Opens Violations in `window`, without waiting for the analysis.
    private func open(_ window: ViolationInspectorViewModel) -> Task<Void, any Error> {
        Task { try await window.loadViolations(for: workspace.id, workspace: workspace) }
    }

    /// Starts an analysis as the app does after a change to the configuration.
    private func analyzeElsewhere() -> Task<AnalysisResult, any Error> {
        Task { try await analyzer.analyze(workspace: workspace, configPath: nil) }
    }

    private func rules(in window: ViolationInspectorViewModel) -> [String] {
        window.violations.map(\.ruleID)
    }

    private func wait(for condition: @escaping @MainActor () -> Bool) async -> Bool {
        await UIAsyncTestHelpers.waitForConditionOnMainActor(timeout: 5.0) { condition() }
    }

    @Test("opening Violations while an analysis runs waits for that one")
    func openingJoins() async throws {
        let running = analyzeElsewhere()
        try await swiftLint.waitForLints(1)
        let window = makeWindow()
        let opening = open(window)
        #expect(await wait { window.waitingRuns == 1 })
        await swiftLint.finishLint(reporting: "todo")
        try await opening.value
        _ = try await running.value

        #expect(await swiftLint.lintCount == 1)
        #expect(rules(in: window) == ["todo"])
    }

    @Test("a refresh starts over, since the code may have changed")
    func refreshStartsOver() async throws {
        let window = makeWindow()
        let opening = open(window)
        try await swiftLint.waitForLints(1)
        let refresh = Task { try await window.refreshViolations() }
        try await swiftLint.waitForLints(2)
        await swiftLint.finishLint(reporting: "force_cast")
        try await refresh.value
        try await opening.value

        #expect(rules(in: window) == ["force_cast"])
        #expect(window.problem == nil)
    }

    @Test("an analysis that is started elsewhere shows in the open list, and isn't announced")
    func followsOthers() async throws {
        var announced = 0
        let window = makeWindow { _ in announced += 1 }
        let opening = open(window)
        try await swiftLint.waitForLints(1)
        await swiftLint.finishLint(reporting: "todo")
        try await opening.value
        #expect(announced == 1)

        let failing = analyzeElsewhere()
        try await swiftLint.waitForLints(2)
        await swiftLint.failLint()
        _ = try? await failing.value
        #expect(await wait { window.problem == failureShown })
        #expect(rules(in: window) == ["todo"])

        let succeeding = analyzeElsewhere()
        try await swiftLint.waitForLints(3)
        await swiftLint.finishLint(reporting: "force_cast")
        _ = try await succeeding.value
        #expect(await wait { window.problem == nil && rules(in: window) == ["force_cast"] })
        #expect(announced == 1)
    }

    @Test("a load whose analysis was replaced shows how the newer one went", arguments: [true, false])
    func replaced(succeeds: Bool) async throws {
        let window = makeWindow()
        let opening = open(window)
        try await swiftLint.waitForLints(1)
        let newer = analyzeElsewhere()
        try await swiftLint.waitForLints(2)
        if succeeds {
            await swiftLint.finishLint(reporting: "force_cast")
        } else {
            await swiftLint.failLint()
        }
        _ = try? await newer.value
        try await opening.value

        #expect(await wait {
            succeeds ? rules(in: window) == ["force_cast"] : window.problem == failureShown
        })
    }

    @Test("two windows share an analysis, and both say how it went", arguments: [true, false])
    func twoWindows(succeeds: Bool) async throws {
        var announced = 0
        let windows = (1...2).map { _ in makeWindow { _ in announced += 1 } }
        let openings = windows.map(open)
        #expect(await wait { windows.allSatisfy { $0.waitingRuns == 1 } })
        try await swiftLint.waitForLints(1)
        if succeeds {
            await swiftLint.finishLint(reporting: "todo")
        } else {
            await swiftLint.failLint()
        }
        for opening in openings { try await opening.value }

        #expect(await swiftLint.lintCount == 1)
        for window in windows {
            #expect(rules(in: window) == (succeeds ? ["todo"] : []))
            #expect(window.problem == (succeeds ? nil : failureShown))
        }
        #expect(announced == (succeeds ? 1 : 0), "one analysis is one notification")
    }

    @Test("a load that ends after its workspace was left doesn't touch the Dock badge", arguments: [true, false])
    func badge(isOpen: Bool) async throws {
        var badges: [String?] = []
        let window = makeWindow()
        window.showDockBadge = { badges.append($0) }
        window.isOpen = { [workspace] in isOpen && $0 == workspace.id }
        let opening = open(window)
        try await swiftLint.waitForLints(1)
        await swiftLint.finishLint(reporting: "todo")
        try await opening.value

        #expect(badges == (isOpen ? ["1"] : []))
    }

    @Test("a refresh in one window shows in the other", arguments: [true, false])
    func refreshInOneWindow(succeeds: Bool) async throws {
        let windows = [makeWindow(), makeWindow()]
        let openings = windows.map(open)
        try await swiftLint.waitForLints(1)
        await swiftLint.finishLint(reporting: "todo")
        for opening in openings { try await opening.value }

        let refresh = Task { try await windows[0].refreshViolations() }
        try await swiftLint.waitForLints(2)
        if succeeds {
            await swiftLint.finishLint(reporting: "force_cast")
        } else {
            await swiftLint.failLint()
        }
        _ = try? await refresh.value

        for window in windows {
            #expect(await wait {
                rules(in: window) == [succeeds ? "force_cast" : "todo"]
                    && window.problem == (succeeds ? nil : failureShown)
            })
        }
    }

    @Test("another workspace's analysis changes nothing")
    func anotherWorkspace() async throws {
        let window = makeWindow()
        let opening = open(window)
        try await swiftLint.waitForLints(1)
        await swiftLint.finishLint(reporting: "todo")
        try await opening.value

        let other = Workspace(path: TestTempDirectory.make("shared-analysis-other"))
        let analysis = Task { try await analyzer.analyze(workspace: other, configPath: nil) }
        try await swiftLint.waitForLints(2)
        await swiftLint.failLint()
        _ = try? await analysis.value
        for _ in 0..<20 { await Task.yield() }

        #expect(window.problem == nil)
        #expect(rules(in: window) == ["todo"])
    }
}
