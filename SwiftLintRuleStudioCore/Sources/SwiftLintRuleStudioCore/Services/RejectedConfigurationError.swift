//
//  RejectedConfigurationError.swift
//  SwiftLintRuleStudio
//
//  Why a workspace SwiftLint lints with its defaults isn't simulated.
//

import Foundation

/// A simulation refused because SwiftLint rejects the workspace's configuration. A simulated rule is linted
/// alone, which turns it on whatever configuration SwiftLint falls back to, so it would count violations
/// that turning the rule on in the workspace may never show.
nonisolated struct RejectedConfigurationError: LocalizedError, Equatable, Sendable {
    let rejection: RootConfigurationRejection
    let workspaceRoot: String

    var errorDescription: String? {
        let explanation = rejection.explanation(from: workspaceRoot)
        if case .namedBothWays = rejection {
            return "SwiftLint drops this workspace's configuration for its defaults on some runs, so turning a rule "
                + "on may change nothing. \(explanation) Remove one of the two references to simulate."
        }
        return "SwiftLint rejects this workspace's configuration and falls back to its defaults, so turning a rule "
            + "on may change nothing. \(explanation) Fix that to simulate."
    }
}
