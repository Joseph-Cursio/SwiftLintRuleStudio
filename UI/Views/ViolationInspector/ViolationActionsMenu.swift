//
//  ViolationActionsMenu.swift
//  SwiftLintRuleStudio
//
//  The toolbar's Actions menu for the violations selected in the inspector
//

import SwiftLintRuleStudioCore
import SwiftUI

struct ViolationActionsMenu: View {
    let selection: [Violation]
    let canSuppress: Bool
    let onSuppress: () -> Void
    let onUnsuppress: () -> Void
    let onResolve: () -> Void
    let onReopen: () -> Void

    var body: some View {
        Menu {
            if canSuppress {
                Button(action: onSuppress) {
                    Label("Suppress Selected", systemImage: "eye.slash")
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                if selection.contains(where: \.suppressed) {
                    Button(action: onUnsuppress) {
                        Label("Unsuppress Selected", systemImage: "eye")
                    }
                }
            }

            Button(action: onResolve) {
                Label("Mark as Resolved", systemImage: "checkmark.circle")
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            if selection.contains(where: { $0.resolvedAt != nil }) {
                Button(action: onReopen) {
                    Label("Reopen", systemImage: "arrow.uturn.backward.circle")
                }
            }
        } label: {
            Label("Actions", systemImage: "ellipsis.circle")
        }
        .help(canSuppress ? "Suppress or resolve the selected violations" : "Resolve the selected violations")
        .accessibilityIdentifier("ViolationInspectorActionsMenu")
    }
}
