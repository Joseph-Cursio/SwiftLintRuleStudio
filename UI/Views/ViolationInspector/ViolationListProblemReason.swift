//
//  ViolationListProblemReason.swift
//  SwiftLintRuleStudio
//
//  The error behind a problem with the Violations list.
//

import SwiftUI

/// SwiftLint's own output can be long, so it is cut off, with the whole of it as a tooltip.
struct ViolationListProblemReason: View {
    let reason: String

    var body: some View {
        Text(reason)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(10)
            .fixedSize(horizontal: false, vertical: true)
            .help(reason)
    }
}
