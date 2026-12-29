//
//  ViolationListProblemBanner.swift
//  SwiftLintRuleStudio
//
//  Says that the Violations list is out of date.
//

import SwiftUI

/// Above a list that an earlier analysis left.
struct ViolationListProblemBanner: View {
    let problem: ViolationListProblem

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(problem.title)
                    .font(.headline)
                Text("The list may be out of date.")
                    .font(.callout)
                ViolationListProblemReason(reason: problem.reason)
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
        .accessibilityIdentifier("ViolationListProblemBanner")
    }
}

#Preview {
    ViolationListProblemBanner(problem: .analysisFailed("SQL error: attempt to write a readonly database"))
}
