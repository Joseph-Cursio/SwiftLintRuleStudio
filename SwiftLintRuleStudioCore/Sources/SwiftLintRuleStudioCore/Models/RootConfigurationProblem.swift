//
//  RootConfigurationProblem.swift
//  SwiftLintRuleStudio
//

/// What keeps SwiftLint from using a root configuration whose files it can read.
nonisolated struct RootConfigurationProblem: Equatable, Sendable {
    /// False when it uses the configuration on some runs.
    let dropsOnEveryRun: Bool
    /// The reason, as a sentence or two.
    let explanation: String
}
