//
//  OnConfigurationChange.swift
//  SwiftLintRuleStudio
//
//  A view that shows what the workspace's `.swiftlint.yml` says, and reads it again when it may have changed
//

import AppKit
import SwiftLintRuleStudioCore
import SwiftUI

private struct OnConfigurationChange: ViewModifier {
    let action: () -> Void
    @Environment(\.dependencies) private var dependencies: DependencyContainer

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .ruleConfigurationDidChange)) { _ in action() }
            .onReceive(NotificationCenter.default.publisher(for: .configurationDidRestore)) { _ in action() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                action()
            }
            .onReceive(dependencies.workspaceAnalyzer.analysisFinishedPublisher, perform: action)
    }
}

extension View {
    /// Calls `action` whenever the open workspace's configuration may have changed: the app saved it, a backup
    /// was restored over it, the user came back from another app, where they may have edited it, or an analysis
    /// finished. SwiftLint fetches a remote `parent_config` or `child_config` each time it lints.
    func onConfigurationChange(perform action: @escaping () -> Void) -> some View {
        modifier(OnConfigurationChange(action: action))
    }
}
