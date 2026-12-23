//
//  CustomRuleNameBanner.swift
//  SwiftLintRuleStudio
//
//  Warns when the workspace's configuration defines a custom rule with the name of
//  one of SwiftLint's own rules, which SwiftLint itself says nothing about.
//

import SwiftLintRuleStudioCore
import SwiftUI

/// Shown above the sections until the user dismisses it: the name may be meant. The Config Map has its own warning
/// (``CustomRuleConflictBanner``), which stays.
struct CustomRuleNameBanner: View {
    let conflicts: [CustomRuleConflict]
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.title2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Button("Dismiss", action: onDismiss)
                .help("Don't warn about \(names) in this workspace again")
                .accessibilityIdentifier("CustomRuleNameDismissButton")
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.orange.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("CustomRuleNameBanner")
    }

    private var names: String {
        conflicts.map(\.ruleIdentifier).formatted(.list(type: .and))
    }

    private var title: String {
        conflicts.count == 1
            ? "A custom rule has the name of a SwiftLint rule"
            : "Custom rules have the names of SwiftLint rules"
    }

    private var message: String {
        conflicts.count == 1
            ? "Your custom rule \(names) has the same name as one of SwiftLint's own rules. SwiftLint reports both "
                + "under that name, and that name in disabled_rules turns off both. Rename the custom rule to keep "
                + "them apart."
            : "Your custom rules \(names) have the same names as SwiftLint's own rules. SwiftLint reports both rules "
                + "under each name, and the name in disabled_rules turns off both. Rename the custom rules to keep "
                + "them apart."
    }
}

#Preview {
    CustomRuleNameBanner(conflicts: [CustomRuleConflict(ruleIdentifier: "force_cast")]) {
        // Nothing to dismiss in a preview.
    }
    .padding()
}
