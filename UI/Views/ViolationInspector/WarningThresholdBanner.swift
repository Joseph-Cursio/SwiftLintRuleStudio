//
//  WarningThresholdBanner.swift
//  SwiftLintRuleStudio
//
//  Says that the workspace's warnings reach `warning_threshold`, which fails the lint.
//

import SwiftUI

/// Shown above the violations rather than among them: the error SwiftLint adds for this belongs
/// to no file or rule, so there is nothing to open, group or suppress.
struct WarningThresholdBanner: View {
    /// SwiftLint's own message, which names the threshold.
    let message: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text("SwiftLint fails this workspace")
                    .font(.headline)
                Text("\(message) The configuration's warning_threshold makes swiftlint lint report this as an error.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: "exclamationmark.octagon.fill")
                .foregroundStyle(.red)
                .accessibilityHidden(true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("WarningThresholdBanner")
    }
}
