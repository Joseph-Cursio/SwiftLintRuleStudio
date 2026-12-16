//
//  AppCapability.swift
//  SwiftLintRuleStudio
//
//  Edition-specific capabilities the shared UI conditions on. The non-sandboxed
//  Studio target has all of them; the sandboxed Explorer target has none. Most are
//  external-tool integrations (the App Sandbox blocks launching other executables,
//  and SwiftLint is linked in-process rather than detected on disk).
//

public enum AppCapability: String, Sendable, Hashable, CaseIterable {
    /// Detect and use an externally-installed `swiftlint` binary (subprocess
    /// edition). Absent in the in-process edition, where SwiftLint is linked in
    /// and there is nothing to detect.
    case detectInstalledSwiftLint

    /// Open files in Xcode via the `xed` command-line tool. Absent under the App
    /// Sandbox, which blocks launching external executables.
    case openInXcode

    /// Evaluate SourceKit-backed rules during in-app linting. Absent in the
    /// sandboxed edition, where SourceKit cannot load (the in-process backend
    /// sets `SWIFTLINT_DISABLE_SOURCEKIT`), so these rules produce no violations.
    /// When absent, the UI marks such rules as unavailable rather than pretending
    /// they run — see `Rule.isUnavailableForLinting(capabilities:)`.
    case sourceKitRules

    /// Compare the configuration with the one on another git branch, which runs the `git` tool.
    /// Left out of the sandboxed edition, where Branch Diff isn't offered.
    case gitBranchDiff

    /// Mark violations as suppressed, with a reason, in the app's own database. The sandbox
    /// doesn't prevent it. It's left out of the sandboxed edition because the name suggests more
    /// than it does: the source isn't changed, so SwiftLint reports the violation everywhere else.
    case suppressViolations

    /// Save a file at a path the app fills in or the user types. Absent under the App Sandbox,
    /// which refuses to write outside the app's container unless the user picked the file in a
    /// save window. When absent, the UI opens that window instead of showing a path.
    case saveToTypedPath
}
