//
//  ExportReportModel.swift
//  SwiftLintRuleStudio
//

import Foundation
import LintStudioUI
import Observation
import SwiftLintRuleStudioCore

/// The export form's choices and progress: format, what to include, where to write, the
/// violations loaded for it, and an error to report. `ExportReportView` owns one and hands it
/// to `ExportReportContent`.
@MainActor
@Observable
final class ExportReportModel {
    var selectedFormat: ExportFormat = .html {
        didSet { matchOutputPathToFormat() }
    }
    var includeSummary = true
    var includeDetailedList = true
    var includeCodeSnippets = true
    var includeRuleConfig = false
    var outputPath: String = ""
    var isExporting = false
    var exportComplete = false
    var showError = false
    var errorMessage = ""
    var violations: [Violation] = []
    /// Whether an analysis of the workspace has finished. Until then, no violations doesn't mean a clean project.
    var isAnalyzed = true
    /// Why the violations couldn't be read, which leaves none to export.
    var loadError: String?
    var isLoading = false
    @ObservationIgnored private var currentLoad: Task<Void, Never>?

    /// Loads the violations stored for a workspace. For the first load, `isLoading` is set by the time this
    /// returns, so that the form doesn't show a count of 0 first. A later one keeps showing the last result
    /// until it has its own.
    @discardableResult
    func loadViolations(of workspaceId: UUID, from storage: any ViolationStorageProtocol) -> Task<Void, Never> {
        if currentLoad == nil {
            isLoading = true
        }
        currentLoad?.cancel()
        let load = Task {
            let result: Result<[Violation]?, any Error>
            do {
                result = .success(try await Self.violations(of: workspaceId, in: storage))
            } catch {
                result = .failure(error)
            }
            // A newer load took over, after an analysis that finished during this one.
            guard !Task.isCancelled else { return }
            show(result)
        }
        currentLoad = load
        return load
    }

    /// The workspace's violations, or nil when it hasn't been analyzed.
    private static func violations(
        of workspaceId: UUID,
        in storage: any ViolationStorageProtocol
    ) async throws -> [Violation]? {
        guard try await storage.hasAnalysis(of: workspaceId) else { return nil }
        return try await storage.fetchViolations(filter: ViolationFilter(), workspaceId: workspaceId)
    }

    private func show(_ result: Result<[Violation]?, any Error>) {
        isLoading = false
        switch result {
        case .success(let loaded):
            violations = loaded ?? []
            isAnalyzed = loaded != nil
            loadError = nil

        case .failure(let error):
            violations = []
            loadError = "Couldn't load violations: \(error.localizedDescription)"
        }
    }

    /// Gives `outputPath` the selected format's extension in place of another format's. A path
    /// with any other extension, or none, is the user's own choice and stays as it is.
    private func matchOutputPathToFormat() {
        let path = outputPath.lowercased()
        guard let current = ExportFormat.allCases.first(where: { path.hasSuffix(".\($0.fileExtension)") }),
              current != selectedFormat else { return }
        outputPath = outputPath.dropLast(current.fileExtension.count) + selectedFormat.fileExtension
    }
}
