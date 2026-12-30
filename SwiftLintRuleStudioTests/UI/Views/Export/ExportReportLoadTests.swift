import AppKit
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

/// Keeps the workspaces whose violations were asked for.
private final class RecordingViolationStorage: MockViolationStorageForViewModel, @unchecked Sendable {
    var loadedWorkspaceIds: [UUID] = []

    override func hasAnalysis(of workspaceId: UUID) -> Bool {
        loadedWorkspaceIds.append(workspaceId)
        return super.hasAnalysis(of: workspaceId)
    }
}

/// Holds the first load, which finds no analysis, until it is let go. Later ones find one violation.
@MainActor
private final class HeldViolationStorage: ViolationStorageProtocol {
    private var isFirst = true
    private var held: CheckedContinuation<Void, Never>?
    private var onHeld: CheckedContinuation<Void, Never>?

    func hasAnalysis(of _: UUID) async -> Bool {
        guard isFirst else { return true }
        isFirst = false
        await withCheckedContinuation {
            held = $0
            onHeld?.resume()
            onHeld = nil
        }
        return false
    }

    func waitUntilHeld() async {
        guard held == nil else { return }
        await withCheckedContinuation { onHeld = $0 }
    }

    func letGo() {
        held?.resume()
        held = nil
    }

    func fetchViolations(filter _: ViolationFilter, workspaceId _: UUID?) -> [Violation] {
        [ViolationStorageTestHelpers.createTestViolation()]
    }

    func getViolationCount(filter _: ViolationFilter, workspaceId _: UUID?) -> Int { 1 }
    func storeViolations(_: [Violation], for _: UUID) { /* Not used here */ }
    func suppressViolations(_: [UUID], reason _: String) { /* Not used here */ }
    func resolveViolations(_: [UUID]) { /* Not used here */ }
    func unsuppressViolations(_: [UUID]) { /* Not used here */ }
    func reopenViolations(_: [UUID]) { /* Not used here */ }
    func deleteViolations(for _: UUID) { /* Not used here */ }
    func recordAnalysis(of _: UUID, at _: Date) { /* Not used here */ }
}

/// Export Report says so when it can't read the violations, or has no analysis. It said that there were 0
/// (issue #397).
@MainActor
struct ExportReportLoadTests {
    private let workspaceId = UUID()
    private let model = ExportReportModel()

    private func shows(_ text: String) -> Bool {
        let content = ExportReportContent(model: model, savesToTypedPath: false)
        return (try? content.inspect().find(text: text)) != nil
    }

    private func isExportDisabled() throws -> Bool {
        let content = ExportReportContent(model: model, savesToTypedPath: false)
        return try content.inspect().find(button: "Export...").isDisabled()
    }

    @Test("a damaged database isn't shown as a project without violations, and a good one clears the error")
    func damagedDatabase() async throws {
        let path = try ViolationStorageTestHelpers.createTempDatabase()
        defer { ViolationStorageTestHelpers.cleanupTempDatabase(path) }
        let violations = (0..<2_000).map { _ in ViolationStorageTestHelpers.createTestViolation() }
        try await ViolationStorageActor(databasePath: path).storeViolations(violations, for: workspaceId)
        try ViolationStorageTestHelpers.damageDatabase(path)
        // Violations from an earlier visit, which must not be exported as if they were current.
        model.violations = violations

        await model.loadViolations(of: workspaceId, from: try ViolationStorageActor(databasePath: path)).value

        #expect(model.violations.isEmpty)
        #expect(!model.isLoading)
        #expect(shows("Couldn't load violations: SQL error: database disk image is malformed"))
        #expect(!shows("0 violations available for export"))
        #expect(try isExportDisabled())

        let good = try await ViolationStorageTestHelpers.createIsolatedStorage()
        try await good.storeViolations([violations[0]], for: workspaceId)
        await model.loadViolations(of: workspaceId, from: good).value

        #expect(model.loadError == nil)
        #expect(shows("1 violations available for export"))
        #expect(try !isExportDisabled())
    }

    private static let notAnalyzed = "This workspace hasn't been analyzed yet. Open Violations to analyze it."

    @Test("a project that was never analyzed isn't shown as one without violations")
    func neverAnalyzed() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()

        await model.loadViolations(of: workspaceId, from: storage).value

        #expect(shows(Self.notAnalyzed))
        #expect(!shows("0 violations available for export"))
        #expect(try isExportDisabled())

        try await storage.storeViolations([ViolationStorageTestHelpers.createTestViolation()], for: workspaceId)
        try await storage.recordAnalysis(of: workspaceId, at: .now)
        await model.loadViolations(of: workspaceId, from: storage).value

        #expect(!shows(Self.notAnalyzed))
        #expect(shows("1 violations available for export"))
        #expect(try !isExportDisabled())
    }

    @Test("while SwiftLint runs, or once it has failed, the form says so")
    func notes() {
        #expect(ExportReportContent.notAnalyzedNote(.idle) == Self.notAnalyzed)
        #expect(ExportReportContent.outOfDateNote(.idle) == nil)
        // Opening Violations isn't what an analysis under way needs (issue #402).
        #expect(!ExportReportContent.notAnalyzedNote(.running).contains("Open Violations"))
        #expect(ExportReportContent.outOfDateNote(.running)?.contains("from before") == true)
        let failed = AutomaticAnalysis.State.failed("No disk space")
        for note in [ExportReportContent.notAnalyzedNote(failed), ExportReportContent.outOfDateNote(failed)] {
            #expect(note?.contains("Open Violations to see why") == true)
        }
    }

    @Test("a project that was analyzed and has no violations still says that there are 0")
    func cleanProject() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        try await storage.recordAnalysis(of: workspaceId, at: .now)

        let load = model.loadViolations(of: workspaceId, from: storage)
        #expect(shows("Loading violations..."))
        await load.value

        #expect(shows("0 violations available for export"))
        #expect(!shows(Self.notAnalyzed))
        #expect(try isExportDisabled())
    }

    @Test("a load that a newer one replaced doesn't undo it when it ends last")
    func olderLoadEndsLast() async {
        let storage = HeldViolationStorage()
        let older = model.loadViolations(of: workspaceId, from: storage)
        await storage.waitUntilHeld()

        let newer = model.loadViolations(of: workspaceId, from: storage)
        #expect(shows("Loading violations..."))
        await newer.value
        #expect(shows("1 violations available for export"))

        storage.letGo()
        await older.value
        #expect(shows("1 violations available for export"))
    }

    @Test("a reload keeps showing the last count until it has its own")
    func reloadKeepsCount() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()
        try await storage.recordAnalysis(of: workspaceId, at: .now)
        await model.loadViolations(of: workspaceId, from: storage).value

        let reload = model.loadViolations(of: workspaceId, from: storage)

        #expect(shows("0 violations available for export"))
        await reload.value
    }

    @Test("opening another workspace, or an analysis that finishes, loads the violations", .timeLimit(.minutes(1)))
    func otherWorkspace() async throws {
        let base = TestTempDirectory.make("export-report")
        defer { try? FileManager.default.removeItem(at: base) }
        let folders = ["First", "Second"].map { base.appendingPathComponent($0) }
        for folder in folders {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // A folder with no Swift in it isn't opened.
            let file = folder.appendingPathComponent("File.swift")
            try "let value = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }
        let storage = RecordingViolationStorage()
        let container = DependencyContainer.createForTesting(violationStorage: storage)
        let first = try openWorkspace(folders[0], in: container)
        let window = NSWindow(contentViewController: NSHostingController(rootView: SectionDetailView(
            selection: .constant(.exportReport),
            searchText: .constant(""),
            selectedRuleId: .constant(nil),
            ruleBrowserViewModel: nil
        )
        .environment(\.ruleRegistry, container.ruleRegistry)
        .environment(\.dependencies, container)
        .frame(width: 900, height: 600)))
        defer { window.close() }
        window.isReleasedWhenClosed = false

        await waitForLoads(of: [first], in: storage)
        let second = try openWorkspace(folders[1], in: container)
        await waitForLoads(of: [first, second], in: storage)

        let workspace = try #require(container.workspaceManager.currentWorkspace)
        _ = try? await container.workspaceAnalyzer.analyze(workspace: workspace, configPath: nil)
        await waitForLoads(of: [first, second, second], in: storage)
    }

    private func openWorkspace(_ folder: URL, in container: DependencyContainer) throws -> UUID {
        try container.workspaceManager.openWorkspace(at: folder)
        return try #require(container.workspaceManager.currentWorkspace).id
    }

    private func waitForLoads(of workspaceIds: [UUID], in storage: RecordingViolationStorage) async {
        while storage.loadedWorkspaceIds.count < workspaceIds.count, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(storage.loadedWorkspaceIds == workspaceIds)
    }
}
