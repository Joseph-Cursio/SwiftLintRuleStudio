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

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .ruleConfigurationDidChange)) { _ in action() }
            .onReceive(NotificationCenter.default.publisher(for: .configurationDidRestore)) { _ in action() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                action()
            }
    }
}

extension View {
    /// Calls `action` whenever the open workspace's configuration may have changed: the app saved it, a backup
    /// was restored over it, or the user came back from another app, where they may have edited it.
    func onConfigurationChange(perform action: @escaping () -> Void) -> some View {
        modifier(OnConfigurationChange(action: action))
    }
}
