import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing
import ViewInspector

/// Violations says so when its database or an analysis fails. It said "No Violations", or nothing (issue #393).
@MainActor
struct ViolationListProblemTests {
    private let workspace = Workspace(path: TestTempDirectory.make("list-problem"))

    /// A database file with 2,000 violations of the workspace.
    private func makeDatabase() async throws -> (path: URL, violations: [Violation]) {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        let violations = (0..<2_000).map { ViolationInspectorViewModelTestHelpers.createTestViolation(line: $0 + 1) }
        try await ViolationStorageActor(databasePath: path).storeViolations(violations, for: workspace.id)
        return (path, violations)
    }

    private func setWritable(_ isWritable: Bool, _ path: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: isWritable ? 0o644 : 0o444], ofItemAtPath: path.path)
    }

    /// Overwrites the pages that hold rows, and leaves the first ones, which describe the tables.
    private func damage(_ path: URL) throws {
        var contents = try Data(contentsOf: path)
        let page = 4_096
        for start in stride(from: page * 12, to: contents.count - page, by: page) {
            contents.replaceSubrange(start..<(start + page), with: Data(repeating: 0xAB, count: page))
        }
        try contents.write(to: path)
    }

    private func viewModel(
        storage: any ViolationStorageProtocol,
        analyzer: MockWorkspaceAnalyzer? = nil
    ) -> ViolationInspectorViewModel {
        let viewModel = ViolationInspectorViewModel(violationStorage: storage, workspaceAnalyzer: analyzer)
        viewModel.showDockBadge = { _ in }
        viewModel.announceAnalysis = { _ in }
        return viewModel
    }

    private func pane(_ viewModel: ViolationInspectorViewModel) -> ViolationListPane {
        ViolationListPane(viewModel: viewModel, showsSuppressedCount: true)
    }

    private func shows(_ text: String, _ viewModel: ViolationInspectorViewModel) -> Bool {
        (try? pane(viewModel).inspect().find(text: text)) != nil
    }

    @Test("a damaged database isn't shown as a project without violations")
    func damagedDatabase() async throws {
        let (path, _) = try await makeDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        try damage(path)
        let viewModel = viewModel(storage: try ViolationStorageActor(databasePath: path))

        await #expect(throws: ViolationStorageError.self) { try await viewModel.loadViolations(for: workspace.id) }

        #expect(viewModel.problem == .unreadable("SQL error: database disk image is malformed"))
        #expect(shows("The violations can't be read", viewModel))
        #expect(shows("SQL error: database disk image is malformed", viewModel))
        #expect(!shows("No Violations", viewModel))
        #expect(!shows("TOTAL", viewModel))
    }

    @Test("a mark that a read-only database doesn't take is reported, and the violation stays unmarked")
    func readOnlyDatabase() async throws {
        let (path, violations) = try await makeDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        try setWritable(false, path)
        let viewModel = viewModel(storage: try ViolationStorageActor(databasePath: path))
        try await viewModel.loadViolations(for: workspace.id)
        #expect(viewModel.problem == nil)
        let marked = violations[5].id
        let changes: [@MainActor () async throws -> Void] = [
            { try await viewModel.suppressSelectedViolations(reason: "Why") },
            { try await viewModel.resolveSelectedViolations() },
            { try await viewModel.unsuppressViolations([marked]) },
            { try await viewModel.reopenViolations([marked]) },
        ]

        for change in changes {
            viewModel.selectedViolationIds = [marked]
            viewModel.markError = nil
            await #expect(throws: ViolationStorageError.self) { try await change() }

            #expect(viewModel.markError == "SQL error: attempt to write a readonly database")
            #expect(viewModel.selectedViolationIds == [marked])
        }
        #expect(viewModel.violations.count == violations.count)
        #expect(!viewModel.violations.contains { !$0.isOpen })
    }

    @Test("violations of the last workspace go when the next one's can't be read")
    func otherWorkspace() async throws {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        storage.storedViolations = [ViolationInspectorViewModelTestHelpers.createTestViolation()]
        let viewModel = viewModel(storage: storage)
        try await viewModel.loadViolations(for: workspace.id)
        #expect(viewModel.violations.count == 1)

        let (path, _) = try await makeDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        try damage(path)
        viewModel.violationStorage = try ViolationStorageActor(databasePath: path)
        try? await viewModel.loadViolations(for: UUID())

        #expect(viewModel.violations.isEmpty)
    }

    @Test("a failed analysis is reported above the violations of an earlier one", arguments: [true, false])
    func failedAnalysis(isRefresh: Bool) async throws {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        let analyzer = MockWorkspaceAnalyzer(mockStorage: storage)
        analyzer.mockViolations = [ViolationInspectorViewModelTestHelpers.createTestViolation()]
        let viewModel = viewModel(storage: storage, analyzer: analyzer)
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        #expect(viewModel.problem == nil)
        #expect(!shows("The last analysis failed", viewModel))

        analyzer.shouldFail = true
        if isRefresh {
            await #expect(throws: WorkspaceAnalyzerError.self) { try await viewModel.refreshViolations() }
        } else {
            try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        }

        #expect(viewModel.problem == .analysisFailed("Analysis failed: Mock analysis failure"))
        #expect(viewModel.violations.count == 1)
        #expect(shows("The last analysis failed", viewModel))
        #expect(shows("The list may be out of date.", viewModel))
        #expect(shows("TOTAL", viewModel))

        analyzer.shouldFail = false
        try await viewModel.refreshViolations()
        #expect(viewModel.problem == nil)
    }

    @Test("a first analysis that fails isn't shown as a project without violations")
    func failedFirstAnalysis() async throws {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        let analyzer = MockWorkspaceAnalyzer(mockStorage: storage)
        analyzer.shouldFail = true
        let viewModel = viewModel(storage: storage, analyzer: analyzer)

        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)

        #expect(shows("The last analysis failed", viewModel))
        #expect(!shows("No Violations", viewModel))
    }

    @Test("a clean project still says that it has no violations")
    func cleanProject() async throws {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        let viewModel = viewModel(storage: storage, analyzer: MockWorkspaceAnalyzer(mockStorage: storage))

        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)

        #expect(shows("No Violations", viewModel))
        #expect(shows("TOTAL", viewModel))
    }

    @Test("a problem goes with its workspace", arguments: [true, false])
    func problemGoes(isClosed: Bool) async throws {
        let storage = ViolationInspectorViewModelTestHelpers.createMockViolationStorage()
        let analyzer = MockWorkspaceAnalyzer(mockStorage: storage)
        analyzer.shouldFail = true
        let viewModel = viewModel(storage: storage, analyzer: analyzer)
        try await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        #expect(viewModel.problem != nil)

        if isClosed {
            viewModel.clearViolations()
        } else {
            analyzer.shouldFail = false
            let other = Workspace(path: TestTempDirectory.make("list-problem-other"))
            try await viewModel.loadViolations(for: other.id, workspace: other)
        }
        #expect(viewModel.problem == nil)
    }
}
