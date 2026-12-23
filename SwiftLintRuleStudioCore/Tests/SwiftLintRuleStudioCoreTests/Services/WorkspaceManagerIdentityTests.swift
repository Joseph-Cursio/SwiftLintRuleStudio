//
//  WorkspaceManagerIdentityTests.swift
//  SwiftLintRuleStudioTests
//
//  A workspace's id, which its stored violations go by, outlasts its place in the recent list
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct WorkspaceManagerIdentityTests {
    private let defaults = IsolatedUserDefaults.create(for: "WorkspaceManagerIdentityTests")

    /// Opens the folder, and returns the id it has then.
    private func open(_ folder: URL, in manager: WorkspaceManager) throws -> UUID {
        try manager.openWorkspace(at: folder)
        return try #require(manager.currentWorkspace).id
    }

    /// The ways a workspace leaves the recent list while the app runs.
    enum Departure: CaseIterable {
        case removed, cleared, pushedOut
    }

    @Test("A workspace that left the recent list keeps its id for the next time", arguments: Departure.allCases)
    func keepsIdentityOutsideRecentList(departure: Departure) throws {
        let folder = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        let others = try (1...10).map { _ in try WorkspaceTestHelpers.createMinimalSwiftWorkspace() }
        defer { ([folder] + others).forEach(WorkspaceTestHelpers.cleanupWorkspace) }
        let manager = WorkspaceManager(userDefaults: defaults)
        let first = try open(folder, in: manager)

        switch departure {
        case .removed:
            manager.removeFromRecentWorkspaces(try #require(manager.currentWorkspace))

        case .cleared:
            manager.clearRecentWorkspaces()

        case .pushedOut:
            for other in others {
                #expect(try open(other, in: manager) != first)
            }
        }
        try #require(!manager.recentWorkspaces.contains { $0.id == first })

        #expect(try open(folder, in: manager) == first)
        let relaunched = WorkspaceManager(userDefaults: defaults)
        relaunched.clearRecentWorkspaces()
        #expect(try open(folder, in: relaunched) == first)
    }

    @Test("A workspace whose folder is missing at launch has the same id once the folder is back")
    func keepsIdentityWhileFolderIsMissing() throws {
        let folder = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        let away = folder.deletingLastPathComponent().appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { WorkspaceTestHelpers.cleanupWorkspace(folder) }
        let first = try open(folder, in: WorkspaceManager(userDefaults: defaults))

        try FileManager.default.moveItem(at: folder, to: away)
        let relaunched = WorkspaceManager(userDefaults: defaults)
        try FileManager.default.moveItem(at: away, to: folder)

        #expect(relaunched.recentWorkspaces.isEmpty)
        #expect(try open(folder, in: relaunched) == first)
    }

    @Test("A recent list saved before ids were kept apart gives them to the workspaces in it")
    func takesIdentitiesFromOlderRecentList() throws {
        let folder = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(folder) }
        let older = WorkspaceManager(userDefaults: defaults)
        let first = try open(folder, in: older)
        defaults.removeObject(forKey: older.workspaceIDsKey)

        let updated = WorkspaceManager(userDefaults: defaults)
        updated.clearRecentWorkspaces()

        #expect(try open(folder, in: updated) == first)
    }

    @Test("A folder given with and without a trailing slash is one workspace in the recent list")
    func trailingSlashIsSameWorkspace() throws {
        let folder = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(folder) }
        let manager = WorkspaceManager(userDefaults: defaults)

        let first = try open(URL(fileURLWithPath: folder.path, isDirectory: true), in: manager)
        let second = try open(URL(fileURLWithPath: folder.path, isDirectory: false), in: manager)

        #expect(first == second)
        #expect(manager.recentWorkspaces.count == 1)
    }
}
