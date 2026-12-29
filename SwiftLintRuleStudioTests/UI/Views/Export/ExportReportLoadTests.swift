import AppKit
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

/// Keeps the workspaces whose violations were asked for.
private final class RecordingViolationStorage: MockViolationStorageForViewModel, @unchecked Sendable {
    var loadedWorkspaceIds: [UUID?] = []

    override func fetchViolations(filter: ViolationFilter, workspaceId: UUID?) throws -> [Violation] {
        loadedWorkspaceIds.append(workspaceId)
        return try super.fetchViolations(filter: filter, workspaceId: workspaceId)
    }
}

/// Export Report says so when it can't read the violations. It said that there were 0 (issue #397).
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

    @Test("a project without violations still says that there are 0")
    func cleanProject() async throws {
        let storage = try await ViolationStorageTestHelpers.createIsolatedStorage()

        let load = model.loadViolations(of: workspaceId, from: storage)
        #expect(shows("Loading violations..."))
        await load.value

        #expect(shows("0 violations available for export"))
        #expect(try isExportDisabled())
    }

    @Test("opening another workspace loads its violations", .timeLimit(.minutes(1)))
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
