//
//  MutualReferences.swift
//  SwiftLintRuleStudio
//
//  How a SwiftLint takes configs that name each other
//

/// What SwiftLint makes of two configs further down a chain that name each other, one as its parent and the other as
/// its child. That says the same thing twice, which is no conflict.
public enum MutualReferences: Sendable {
    /// It uses them on some runs. On others it drops the whole root configuration for them, or crashes. The
    /// `swiftlint` command does that, as of 0.65.1.
    case usedOnSomeRuns
    /// It uses them each time, as the SwiftLint built into the app does (#352).
    case usedOnEveryRun
}
