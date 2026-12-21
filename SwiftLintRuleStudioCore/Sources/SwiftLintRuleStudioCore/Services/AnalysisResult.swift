//
//  AnalysisResult.swift
//  SwiftLintRuleStudio
//

import Foundation

/// Result of a workspace analysis
public struct AnalysisResult {
    /// Violations found during analysis
    public let violations: [Violation]
    /// Number of Swift files analyzed
    public let filesAnalyzed: Int
    /// Total elapsed time of the analysis
    public let duration: TimeInterval
    /// Timestamp when analysis began
    public let startedAt: Date
    /// Timestamp when analysis finished
    public let completedAt: Date
    /// SHA-256 hash of the config file used, if any
    public let configHash: String?
    /// SwiftLint's message when the workspace has as many warnings as its `warning_threshold`,
    /// or more, which fails the lint; nil otherwise. It belongs to no file or rule, so it isn't
    /// one of `violations`. Only an analysis of the whole workspace sets it.
    public let warningThresholdError: String?

    /// Creates a new analysis result
    public init(
        violations: [Violation],
        filesAnalyzed: Int,
        duration: TimeInterval,
        startedAt: Date,
        completedAt: Date,
        configHash: String? = nil,
        warningThresholdError: String? = nil
    ) {
        self.violations = violations
        self.filesAnalyzed = filesAnalyzed
        self.duration = duration
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.configHash = configHash
        self.warningThresholdError = warningThresholdError
    }
}
