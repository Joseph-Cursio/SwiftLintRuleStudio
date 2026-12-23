//
//  WorkspaceManager+RecentWorkspaces.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation

public extension WorkspaceManager {
    /// Remove a workspace from recent workspaces. Its violations stay, for when it is opened again.
    func removeFromRecentWorkspaces(_ workspace: Workspace) {
        recentWorkspaces.removeAll { $0.id == workspace.id }
        saveRecentWorkspaces()
    }

    /// Clear all recent workspaces. Their violations stay, as with removing one.
    func clearRecentWorkspaces() {
        recentWorkspaces.removeAll()
        saveRecentWorkspaces()
    }

    /// Adds a workspace to the front of the recent list, deduplicating by path
    func addToRecentWorkspaces(_ workspace: Workspace) {
        recentWorkspaces.removeAll { $0.path == workspace.path || $0.id == workspace.id }
        recentWorkspaces.insert(workspace, at: 0)

        if recentWorkspaces.count > maxRecentWorkspaces {
            recentWorkspaces = Array(
                recentWorkspaces.prefix(maxRecentWorkspaces)
            )
        }

        saveRecentWorkspaces()
    }
}
