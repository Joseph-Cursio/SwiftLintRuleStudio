//
//  DockBadge.swift
//  SwiftLintRuleStudio
//
//  The number on the app's icon in the Dock
//

import AppKit
import SwiftLintRuleStudioCore

/// The open workspace's violations that are left to deal with.
@MainActor
enum DockBadge {
    /// What the badge says for `count` open violations. For none, there is no badge.
    static func label(forOpen count: Int) -> String? {
        count == 0 ? nil : "\(count)"
    }

    /// Counts the open workspace's violations again. With none open, or when they can't be read, the badge goes: it
    /// could be another workspace's. It stays as it is when another one was opened meanwhile, which has its own update.
    static func update(
        for dependencies: DependencyContainer,
        show: (String?) -> Void = { NSApp.dockTile.badgeLabel = $0 }
    ) async {
        let manager = dependencies.workspaceManager
        guard let workspaceID = manager.currentWorkspace?.id else {
            show(nil)
            return
        }
        let count = try? await dependencies.violationStorage.getViolationCount(
            filter: ViolationFilter(onlyOpen: true), workspaceId: workspaceID
        )
        guard manager.currentWorkspace?.id == workspaceID else { return }
        show(count.flatMap(label(forOpen:)))
    }
}
