//
//  IgnoredConfigurationBanner.swift
//  SwiftLintRuleStudio
//
//  Warns when SwiftLint can't use the workspace's configuration because of how its files fit together,
//  or because of what one of them holds.
//

import SwiftLintRuleStudioCore
import SwiftUI

/// Shown above every section but the Config Map, which has its own notice, while SwiftLint ignores the workspace's
/// `.swiftlint.yml` for a reason the app can't repair, or in a temporary folder only what it pulls in.
/// ``RuleListsProblemBanner`` is for the one it can.
struct IgnoredConfigurationBanner: View {
    let problem: RootConfigurationProblem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.octagon.fill")
                .foregroundStyle(.red)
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
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.red.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.red.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("IgnoredConfigurationBanner")
    }

    private var title: String {
        (problem.appliesRootConfigAlone
            ? "SwiftLint ignores parent_config and child_config in this .swiftlint.yml"
            : "SwiftLint ignores this .swiftlint.yml") + (problem.dropsOnEveryRun ? "" : " on some runs")
    }

    private var message: String {
        // The banner shows plain text, not Markdown. SwiftLint can't lint at all in some of these cases: in the
        // sandboxed edition, or when it stops at a folder's own config, which is one that this file pulls in. Such a
        // config can also still count for its folder, so this says nothing of the pulled-in ones.
        let reason = problem.plainExplanation
        if problem.appliesRootConfigAlone {
            return reason + " "
                + RootConfigurationProblem.rootAloneExplanation(onEveryRun: problem.dropsOnEveryRun)
        }
        return reason
            + (problem.dropsOnEveryRun ? " " : " On those runs ")
            + "SwiftLint uses no setting from this file. "
            + "Where it can still lint, it goes by its default configuration. "
            + "The app still shows each rule as the file sets it, and changes you make in it "
            + (problem.dropsOnEveryRun ? "have no effect until this is fixed." : "don't count on those runs.")
    }
}

#Preview {
    IgnoredConfigurationBanner(problem: RootConfigurationProblem(
        dropsOnEveryRun: true,
        explanation: "../base.yml can't be opened, or isn't valid YAML."
    ))
    .padding()
}
