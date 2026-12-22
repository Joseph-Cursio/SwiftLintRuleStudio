//
//  HoldsUnsavedChange.swift
//  SwiftLintRuleStudio
//
//  A view whose change is asked about before another workspace opens
//

import SwiftLintRuleStudioCore
import SwiftUI

private struct HoldsUnsavedChange: ViewModifier {
    let holder: any UnsavedChangeHolder
    let savedFirst: Bool
    @Environment(\.dependencies) private var dependencies: DependencyContainer

    func body(content: Content) -> some View {
        content
            .onAppear { dependencies.workspaceManager.unsavedChanges.watch(holder, savedFirst: savedFirst) }
            .onDisappear { dependencies.workspaceManager.unsavedChanges.unwatch(holder) }
    }
}

extension View {
    /// While this view is shown, opening another workspace asks about the change `holder` has.
    func holdsUnsavedChange(_ holder: any UnsavedChangeHolder, savedFirst: Bool = false) -> some View {
        modifier(HoldsUnsavedChange(holder: holder, savedFirst: savedFirst))
    }
}
