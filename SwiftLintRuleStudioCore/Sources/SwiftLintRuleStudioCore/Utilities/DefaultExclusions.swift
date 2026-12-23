//
//  DefaultExclusions.swift
//  SwiftLintRuleStudio
//
//  Canonical list of directories to exclude from SwiftLint analysis.
//  Used by ImpactSimulator, WorkspaceAnalyzer, and WorkspaceManager
//  to ensure consistent behavior across all analysis paths.
//

import Foundation

/// Canonical directory exclusions for SwiftLint analysis
public enum DefaultExclusions {
    /// Canonical list of directory names to exclude from SwiftLint analysis.
    /// These are build artifacts, dependency caches, and metadata directories
    /// that contain third-party or generated code.
    nonisolated public static let directories: [String] = [
        ".build",
        "DerivedData",
        ".git",
        "Pods",
        "Carthage",
        ".swiftpm",
        "node_modules",
        "Build",
    ]

    /// Whether a walk through a workspace skips `url`, going by its name alone. Asked of each folder as the walk
    /// comes to it, this leaves the folders the workspace itself is in out of it: one in `~/Build` is a workspace
    /// like any other.
    nonisolated public static func excludes(_ url: URL) -> Bool {
        directories.contains(url.lastPathComponent)
    }

    /// Merge default exclusions with an existing exclusion list.
    /// Preserves the order and entries of `existing`, then appends any
    /// defaults that are not already present (case-sensitive comparison).
    ///
    /// Deduplication happens only *across the seam*: a default already named in
    /// `existing` is not appended a second time. `existing` itself is copied
    /// verbatim, so any repeats the caller passed in survive — the result is not
    /// a deduplicated list, and cannot be one without breaking the guarantee that
    /// `existing` is preserved as a prefix.
    /// - Parameter existing: The user's current exclusion list (may be nil or empty).
    /// - Returns: `existing` verbatim, followed by the defaults it does not
    ///   already contain. Empty or `nil` input yields ``directories``.
    public static func mergedWith(existing: [String]?) -> [String] {
        guard let existing, !existing.isEmpty else {
            return directories
        }

        let existingSet = Set(existing)
        let missingDefaults = directories.filter { !existingSet.contains($0) }
        return existing + missingDefaults
    }
}
