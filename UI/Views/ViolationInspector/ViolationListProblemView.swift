//
//  ViolationListProblemView.swift
//  SwiftLintRuleStudio
//
//  Says that the Violations list is empty for want of an answer, not of violations.
//

import SwiftUI

/// In place of the list when there is nothing to show. "No Violations" would read as a clean project.
struct ViolationListProblemView: View {
    let problem: ViolationListProblem
    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 48

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: iconSize))
                .foregroundStyle(.red)
                .accessibilityHidden(true)

            Text(problem.title)
                .font(.title2)
                .fontWeight(.semibold)

            Text("The project may still have violations.")
                .font(.subheadline)

            ViolationListProblemReason(reason: problem.reason)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ViolationListProblemView")
    }
}

#Preview {
    ViolationListProblemView(problem: .unreadable("SQL error: database disk image is malformed"))
}
