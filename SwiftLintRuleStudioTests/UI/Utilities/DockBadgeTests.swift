import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

private final class UnreadableViolationStorage: MockViolationStorageForViewModel, @unchecked Sendable {
    override func getViolationCount(filter _: ViolationFilter, workspaceId _: UUID?) throws -> Int {
        throw CocoaError(.fileReadCorruptFile)
    }
}

/// The Dock icon's number after an analysis that ran while Violations wasn't on screen (issue #390).
@MainActor
struct DockBadgeTests {
    private let storage = MockViolationStorageForViewModel()

    private func shown(for dependencies: DependencyContainer) async -> [String?] {
        var shown: [String?] = []
        await DockBadge.update(for: dependencies) { shown.append($0) }
        return shown
    }

    @Test("it counts the open workspace's open violations, and goes when there are none")
    func countsOpenViolations() async throws {
        let folder = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(folder) }
        let manager = WorkspaceManager.createForTesting(testName: #function)
        try manager.openWorkspace(at: folder)
        let dependencies = DependencyContainer.createForTesting(violationStorage: storage, workspaceManager: manager)

        #expect(await shown(for: dependencies) == [nil])
        storage.storedViolations = [
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 1),
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 2),
            ViolationInspectorViewModelTestHelpers.createTestViolation(line: 3, suppressed: true),
        ]
        #expect(await shown(for: dependencies) == ["2"])
    }

    @Test("it goes when the violations can't be read, since it could be the last workspace's")
    func unreadable() async throws {
        let folder = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(folder) }
        let manager = WorkspaceManager.createForTesting(testName: #function)
        try manager.openWorkspace(at: folder)
        let dependencies = DependencyContainer.createForTesting(
            violationStorage: UnreadableViolationStorage(), workspaceManager: manager
        )
        #expect(await shown(for: dependencies) == [nil])
    }

    @Test("with no workspace open it goes")
    func noWorkspace() async {
        let dependencies = DependencyContainer.createForTesting(
            violationStorage: storage, workspaceManager: WorkspaceManager.createForTesting(testName: #function)
        )
        #expect(await shown(for: dependencies) == [nil])
    }
}
