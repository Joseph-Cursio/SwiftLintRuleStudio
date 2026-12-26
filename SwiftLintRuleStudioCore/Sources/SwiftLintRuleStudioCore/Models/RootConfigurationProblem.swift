//
//  RootConfigurationProblem.swift
//  SwiftLintRuleStudio
//

import Foundation

/// Why SwiftLint still applies the root config by itself where it drops the root configuration; see
/// ``ConfigTree/appliesRootConfigAlone``. Either way, the folder it runs in isn't spelled as those of the files.
nonisolated public enum RootConfigAloneCause: Equatable, Sendable {
    /// The project is under `/private`, as `/tmp` and `/var` are.
    case underPrivate
    /// The project was opened by another path than its real one.
    case openedByAnotherPath

    /// What SwiftLint does with the root config then, and where: on every run, or only on those where it drops the
    /// configuration. It can still stop at a folder's own config, and the sandboxed edition at any file it can't read.
    public func explanation(onEveryRun: Bool) -> String {
        let (cause, always) = switch self {
        case .underPrivate: ("The project is under /private, where temporary folders are.", "There")

        case .openedByAnotherPath:
            ("The project was opened by a path that isn't its real one, such as through a symlink.", "That way")
        }
        return "\(cause) \(onEveryRun ? always : "On those runs"), "
            + "where SwiftLint can still lint, it goes by the rules and their settings in the project's own "
            + ".swiftlint.yml, but by nothing else in it, such as excluded and included, and not in a folder that has "
            + "a .swiftlint.yml of its own."
    }
}

/// What keeps SwiftLint from using a root configuration, the root config with those it pulls in.
nonisolated public struct RootConfigurationProblem: Equatable, Sendable {
    /// False when it uses the configuration on some runs.
    public let dropsOnEveryRun: Bool
    /// Why SwiftLint then applies the root config by itself, without those it pulls in, or nil if it doesn't.
    public let rootAloneCause: RootConfigAloneCause?
    /// The reason, as a sentence or two. The names of settings and rules are in backticks.
    public let explanation: String

    /// ``explanation`` for a place that shows plain text, not Markdown.
    public var plainExplanation: String { explanation.replacingOccurrences(of: "`", with: "") }

    public init(dropsOnEveryRun: Bool, explanation: String, rootAloneCause: RootConfigAloneCause? = nil) {
        self.dropsOnEveryRun = dropsOnEveryRun
        self.rootAloneCause = rootAloneCause
        self.explanation = explanation
    }
}
