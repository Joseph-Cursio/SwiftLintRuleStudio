//
//  RootConfigurationProblem.swift
//  SwiftLintRuleStudio
//

import Foundation

/// What keeps SwiftLint from using a root configuration, the root config with those it pulls in.
nonisolated public struct RootConfigurationProblem: Equatable, Sendable {
    /// False when it uses the configuration on some runs.
    public let dropsOnEveryRun: Bool
    /// Whether SwiftLint then applies the root config by itself, without those it pulls in: see
    /// ``ConfigTree/appliesRootConfigAlone``.
    public let appliesRootConfigAlone: Bool
    /// The reason, as a sentence or two. The names of settings and rules are in backticks.
    public let explanation: String

    /// What SwiftLint does with a root config that it applies by itself, and where: on every run, or only on those
    /// where it drops the configuration. It can still stop at a folder's own config, and the sandboxed edition at any
    /// file it can't read.
    public static func rootAloneExplanation(onEveryRun: Bool) -> String {
        "The project is under /private, where temporary folders are. \(onEveryRun ? "There" : "On those runs"), "
            + "where SwiftLint can still lint, it goes by the rules and their settings in the project's own "
            + ".swiftlint.yml, but by nothing else in it, such as excluded and included, and not in a folder that has "
            + "a .swiftlint.yml of its own."
    }

    /// ``explanation`` for a place that shows plain text, not Markdown.
    public var plainExplanation: String { explanation.replacingOccurrences(of: "`", with: "") }

    public init(dropsOnEveryRun: Bool, explanation: String, appliesRootConfigAlone: Bool = false) {
        self.dropsOnEveryRun = dropsOnEveryRun
        self.appliesRootConfigAlone = appliesRootConfigAlone
        self.explanation = explanation
    }
}
