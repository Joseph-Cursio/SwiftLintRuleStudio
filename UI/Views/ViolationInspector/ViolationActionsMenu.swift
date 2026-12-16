//
//  ViolationActionsMenu.swift
//  SwiftLintRuleStudio
//
//  The toolbar's Actions menu for the violations selected in the inspector
//

import SwiftUI

struct ViolationActionsMenu: View {
    let canSuppress: Bool
    let onSuppress: () -> Void
    let onResolve: () -> Void

    var body: some View {
        Menu {
            if canSuppress {
                Button(action: onSuppress) {
                    Label("Suppress Selected", systemImage: "eye.slash")
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            }

            Button(action: onResolve) {
                Label("Mark as Resolved", systemImage: "checkmark.circle")
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
        } label: {
            Label("Actions", systemImage: "ellipsis.circle")
        }
        .help(canSuppress ? "Suppress or resolve the selected violations" : "Resolve the selected violations")
        .accessibilityIdentifier("ViolationInspectorActionsMenu")
    }
}
