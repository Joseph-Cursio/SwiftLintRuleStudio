//
//  RootConfigurationProblem.swift
//  SwiftLintRuleStudio
//

/// What keeps SwiftLint from using a root configuration, the root config with those it pulls in.
nonisolated public struct RootConfigurationProblem: Equatable, Sendable {
    /// False when it uses the configuration on some runs.
    public let dropsOnEveryRun: Bool
    /// The reason, as a sentence or two. The names of settings and rules are in backticks.
    public let explanation: String

    public init(dropsOnEveryRun: Bool, explanation: String) {
        self.dropsOnEveryRun = dropsOnEveryRun
        self.explanation = explanation
    }
}
