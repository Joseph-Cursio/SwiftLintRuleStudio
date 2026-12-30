//
//  AnalysisOutcome.swift
//  SwiftLintRuleStudio
//

import Foundation

/// How an analysis of a workspace ended.
public struct AnalysisOutcome {
    /// The workspace that was analyzed.
    public let workspaceID: UUID
    /// What it found, or why it failed.
    public let result: Result<AnalysisResult, any Error>

    /// Creates the outcome of an analysis of the workspace with `workspaceID`.
    public init(workspaceID: UUID, result: Result<AnalysisResult, any Error>) {
        self.workspaceID = workspaceID
        self.result = result
    }
}
