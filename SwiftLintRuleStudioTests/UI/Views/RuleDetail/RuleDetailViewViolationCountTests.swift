//
//  RuleDetailViewViolationCountTests.swift
//  SwiftLintRuleStudioTests
//
//  The rule detail view's "Current Violations" count: loaded from violation storage when the
//  view appears, and reloaded when an analysis finishes. Until one has, there is no count.
//

import Combine
import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

/// Violation storage whose count query fails, as a locked or corrupt database would.
private final class FailingViolationStorage: ViolationStorageProtocol, @unchecked Sendable {
    struct ReadError: LocalizedError {
        var errorDescription: String? { "database is locked" }
    }

    func storeViolations(_: [Violation], for _: UUID) throws { throw ReadError() }
    func fetchViolations(filter _: ViolationFilter, workspaceId _: UUID?) throws -> [Violation] { throw ReadError() }
    func suppressViolations(_: [UUID], reason _: String) throws { throw ReadError() }
    func resolveViolations(_: [UUID]) throws { throw ReadError() }
    func unsuppressViolations(_: [UUID]) throws { throw ReadError() }
    func reopenViolations(_: [UUID]) throws { throw ReadError() }
    func deleteViolations(for _: UUID) throws { throw ReadError() }
    func getViolationCount(filter _: ViolationFilter, workspaceId _: UUID?) throws -> Int { throw ReadError() }
    func recordAnalysis(of _: UUID, at _: Date) throws { throw ReadError() }
    func hasAnalysis(of _: UUID) throws -> Bool { throw ReadError() }
}

/// An analyzer the test drives: sending `true` then `false` is an analysis starting and finishing.
@MainActor
private final class ControllableWorkspaceAnalyzer: WorkspaceAnalyzerProtocol {
    let analyzing = CurrentValueSubject<Bool, Never>(false)

    var isAnalyzing: Bool { analyzing.value }
    var isAnalyzingPublisher: AnyPublisher<Bool, Never> { analyzing.eraseToAnyPublisher() }
    var progressPublisher: AnyPublisher<AnalysisProgress?, Never> { Just(nil).eraseToAnyPublisher() }
    var outcomePublisher: AnyPublisher<AnalysisOutcome, Never> { Empty().eraseToAnyPublisher() }

    func analyze(workspace _: Workspace, configPath _: URL?) throws -> AnalysisResult {
        AnalysisResult(violations: [], filesAnalyzed: 0, duration: 0, startedAt: .now, completedAt: .now)
    }

    func analyzeUnlessRunning(workspace: Workspace, configPath: URL?) throws -> AnalysisResult {
        try analyze(workspace: workspace, configPath: configPath)
    }
}

@MainActor
struct RuleDetailViewViolationCountTests {
    private static let rule = Rule(
        id: "test_rule",
        name: "Test Rule",
        description: "Test description",
        category: .lint,
        isOptIn: false
    )

    /// Three open violations of `test_rule`, plus ones the count must leave out: a suppressed
    /// one of the same rule and two of another rule.
    private static func storageWithViolations() -> MockViolationStorageForViewModel {
        let storage = MockViolationStorageForViewModel()
        var resolved = ViolationInspectorViewModelTestHelpers.createTestViolation(line: 7)
        resolved.resolvedAt = .now
        storage.storedViolations = [
            resolved,
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 1),
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 2),
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 3),
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 4, suppressed: true),
            ViolationInspectorViewModelTestHelpers.createTestViolation(ruleID: "other_rule", line: 5),
            ViolationInspectorViewModelTestHelpers.createTestViolation(ruleID: "other_rule", line: 6),
        ]
        return storage
    }

    /// Host the rule detail view, loading its count into `count`, so its tasks run. It is hosted
    /// under the calling test's name, which that test's `ViewHosting.expel()` removes.
    private static func host(
        _ count: RuleViolationCount,
        container: DependencyContainer,
        function: String = #function
    ) {
        let view = RuleDetailView(rule: rule, viewModel: RuleDetailViewModel(rule: rule), violationCount: count)
            .environment(\.dependencies, container)
        ViewHosting.expel(function: function)
        ViewHosting.host(view: view, function: function)
    }

    private static func container(
        storage: any ViolationStorageProtocol,
        workspaceManager: WorkspaceManager,
        analyzer: ControllableWorkspaceAnalyzer,
        testName: String = #function
    ) -> DependencyContainer {
        DependencyContainer(
            swiftLintCLI: MockSwiftLintCLIActor(),
            cacheManager: CacheManager.createForTesting(),
            violationStorage: storage,
            workspaceManager: workspaceManager,
            onboardingManager: OnboardingManager.createForTesting(testName: testName),
            workspaceAnalyzer: analyzer,
            userDefaults: IsolatedUserDefaults.create(for: testName)
        )
    }

    /// Whether `count` reaches `expected` within three seconds.
    private static func wait(for expected: RuleViolationCount.State, in count: RuleViolationCount) async -> Bool {
        await UIAsyncTestHelpers.waitForConditionOnMainActor(timeout: 3.0) { count.state == expected }
    }

    private static func texts(
        for state: RuleViolationCount.State,
        analysis: AutomaticAnalysis.State = .idle
    ) throws -> [String] {
        try RuleDetailView(rule: rule)
            .violationsCountView(state: state, analysis: analysis)
            .inspect()
            .findAll(ViewType.Text.self)
            .map { try $0.string() }
    }

    private static func load(
        _ count: RuleViolationCount,
        storage: any ViolationStorageProtocol,
        workspaceID: UUID? = UUID()
    ) async {
        await count.load(ruleID: "test_rule", workspaceID: workspaceID, storage: storage)
    }

    // MARK: - Loading

    @Test("Counts the rule's open stored violations")
    func countsOpenViolationsOfTheRule() async {
        let count = RuleViolationCount()
        await Self.load(count, storage: Self.storageWithViolations())
        #expect(count.state == .loaded(3))
    }

    @Test("With no workspace open the count is 0")
    func noWorkspaceCountsZero() async {
        let count = RuleViolationCount()
        await Self.load(count, storage: Self.storageWithViolations(), workspaceID: nil)
        #expect(count.state == .loaded(0))
    }

    @Test("A failed read says why instead of showing 0")
    func failedReadReportsTheError() async {
        let count = RuleViolationCount()
        await Self.load(count, storage: FailingViolationStorage())
        #expect(count.state == .failed("Couldn't load violations: database is locked"))
    }

    @Test("A workspace never analyzed has no count, rather than 0")
    func neverAnalyzedHasNoCount() async {
        let count = RuleViolationCount()
        // Another workspace's analysis says nothing about this one.
        let storage = MockViolationStorageForViewModel()
        storage.analyzedWorkspaceIDs = [UUID()]
        await Self.load(count, storage: storage)
        #expect(count.state == .notAnalyzed)
    }

    @Test("A workspace analyzed clean counts 0")
    func analyzedCleanCountsZero() async {
        let workspaceID = UUID()
        let count = RuleViolationCount()
        let storage = MockViolationStorageForViewModel()
        storage.analyzedWorkspaceIDs = [workspaceID]
        await Self.load(count, storage: storage, workspaceID: workspaceID)
        #expect(count.state == .loaded(0))
    }

    @Test(
        "A rule without open violations counts 0 when the analysis stored others",
        arguments: [
            ViolationInspectorViewModelTestHelpers.createTestViolation(ruleID: "other_rule"),
            ViolationInspectorViewModelTestHelpers.createTestViolation(suppressed: true),
        ]
    )
    func otherStoredViolationsCountZero(_ stored: Violation) async {
        let storage = MockViolationStorageForViewModel()
        storage.storedViolations = [stored]
        let count = RuleViolationCount()
        await Self.load(count, storage: storage)
        #expect(count.state == .loaded(0))
    }

    // MARK: - The section

    @Test("The section shows a loaded count, singular and plural")
    func sectionShowsCount() throws {
        #expect(try Self.texts(for: .loaded(3)) == ["Current Violations", "3", "violations", "in current workspace"])
        #expect(try Self.texts(for: .loaded(1)) == ["Current Violations", "1", "violation", "in current workspace"])
        #expect(try Self.texts(for: .loaded(0)) == ["Current Violations", "0", "violations"])
    }

    @Test("The section says a workspace isn't analyzed yet, and shows no number")
    func sectionShowsNotAnalyzed() throws {
        #expect(try Self.texts(for: .notAnalyzed) == ["Current Violations", "Not analyzed yet"])
    }

    @Test("The section shows why the count failed to load, and no number")
    func sectionShowsFailure() throws {
        let texts = try Self.texts(for: .failed("Couldn't load violations: database is locked"))
        #expect(texts == ["Current Violations", "Couldn't load violations: database is locked"])
    }

    @Test("The section says when a count is from before an analysis that is running or failed")
    func sectionShowsCountFromBefore() throws {
        let count = ["Current Violations", "0", "violations"]
        #expect(try Self.texts(for: .loaded(0), analysis: .running)
            == count + ["From before. SwiftLint is running\u{2026}"])
        #expect(try Self.texts(for: .loaded(0), analysis: .failed("No disk space"))
            == count + ["From before, as the last analysis failed. Open Violations to see why."])
    }

    @Test("A count is green or orange only while it is current", arguments: [0, 3])
    func countColor(count: Int) throws {
        func color(_ analysis: AutomaticAnalysis.State) throws -> Color? {
            let section = RuleDetailView(rule: Self.rule)
                .violationsCountView(state: .loaded(count), analysis: analysis)
            return try section.inspect().find(text: "\(count)").attributes().foregroundColor()
        }
        #expect(try color(.idle) == (count == 0 ? .green : .orange))
        #expect(try color(.running) == .secondary)
        #expect(try color(.failed("No disk space")) == .secondary)
    }

    @Test("The section says why a workspace has no count yet")
    func sectionShowsFirstAnalysis() throws {
        #expect(try Self.texts(for: .notAnalyzed, analysis: .running)
            == ["Current Violations", "SwiftLint is running\u{2026}"])
        #expect(try Self.texts(for: .notAnalyzed, analysis: .failed("No disk space"))
            == ["Current Violations", "Not analyzed yet", "The analysis failed. Open Violations to see why."])
    }

    // MARK: - When the view loads it

    @Test("The view loads the stored count for its rule when it appears")
    func viewLoadsStoredCount() async throws {
        let tempDir = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(tempDir) }
        let workspaceManager = WorkspaceManager.createForTesting(testName: #function)
        try workspaceManager.openWorkspace(at: tempDir)
        let container = DependencyContainer.createForTesting(
            violationStorage: Self.storageWithViolations(),
            workspaceManager: workspaceManager
        )
        let count = RuleViolationCount()

        Self.host(count, container: container)
        defer { ViewHosting.expel() }

        #expect(await Self.wait(for: .loaded(3), in: count))
    }

    @Test("With no workspace open the view loads 0")
    func viewWithoutWorkspaceLoadsZero() async {
        let container = DependencyContainer.createForTesting(
            violationStorage: Self.storageWithViolations(),
            workspaceManager: WorkspaceManager.createForTesting(testName: #function)
        )
        let count = RuleViolationCount()

        Self.host(count, container: container)
        defer { ViewHosting.expel() }

        #expect(await Self.wait(for: .loaded(0), in: count))
    }

    @Test("A new workspace shows no count until its first analysis finishes, then 0 when it is clean")
    func viewShowsZeroOnceAnalyzedClean() async throws {
        let tempDir = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(tempDir) }
        let workspaceManager = WorkspaceManager.createForTesting(testName: #function)
        try workspaceManager.openWorkspace(at: tempDir)
        let workspaceID = try #require(workspaceManager.currentWorkspace?.id)
        let storage = MockViolationStorageForViewModel()
        let analyzer = ControllableWorkspaceAnalyzer()
        let container = Self.container(storage: storage, workspaceManager: workspaceManager, analyzer: analyzer)
        let count = RuleViolationCount()

        Self.host(count, container: container)
        defer { ViewHosting.expel() }
        #expect(await Self.wait(for: .notAnalyzed, in: count))

        analyzer.analyzing.send(true)
        storage.analyzedWorkspaceIDs = [workspaceID]
        analyzer.analyzing.send(false)

        #expect(await Self.wait(for: .loaded(0), in: count))
    }

    @Test("The view reloads the count when an analysis finishes")
    func viewReloadsAfterAnalysis() async throws {
        let tempDir = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(tempDir) }
        let workspaceManager = WorkspaceManager.createForTesting(testName: #function)
        try workspaceManager.openWorkspace(at: tempDir)
        let storage = MockViolationStorageForViewModel()
        storage.storedViolations = [ViolationInspectorViewModelTestHelpers.createTestViolation()]
        let analyzer = ControllableWorkspaceAnalyzer()
        let container = Self.container(storage: storage, workspaceManager: workspaceManager, analyzer: analyzer)
        let count = RuleViolationCount()

        Self.host(count, container: container)
        defer { ViewHosting.expel() }
        #expect(await Self.wait(for: .loaded(1), in: count))

        // The analysis stores what it found, then finishes.
        storage.storedViolations = Self.storageWithViolations().storedViolations
        analyzer.analyzing.send(true)
        analyzer.analyzing.send(false)

        #expect(await Self.wait(for: .loaded(3), in: count))
    }
}
