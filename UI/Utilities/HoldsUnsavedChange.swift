//
//  HoldsUnsavedChange.swift
//  SwiftLintRuleStudio
//
//  A view whose change is asked about before another workspace opens or the app quits
//

import SwiftLintRuleStudioCore
import SwiftUI

private struct HoldsUnsavedChange: ViewModifier {
    let holder: any UnsavedChangeHolder
    let turn: UnsavedChanges.Turn
    let keptWhenGone: Bool
    @Environment(\.dependencies) private var dependencies: DependencyContainer

    func body(content: Content) -> some View {
        content
            .onAppear { dependencies.workspaceManager.unsavedChanges.watch(holder, saved: turn) }
            .onDisappear { dependencies.workspaceManager.unsavedChanges.unwatch(holder, keepingChange: keptWhenGone) }
    }
}

extension View {
    /// While this view is shown, opening another workspace and quitting ask about the change `holder` has. With
    /// `keptWhenGone`, they go on doing so after that, until the change is saved or let go.
    func holdsUnsavedChange(
        _ holder: any UnsavedChangeHolder, saved turn: UnsavedChanges.Turn = .second, keptWhenGone: Bool = false
    ) -> some View {
        modifier(HoldsUnsavedChange(holder: holder, turn: turn, keptWhenGone: keptWhenGone))
    }
}
