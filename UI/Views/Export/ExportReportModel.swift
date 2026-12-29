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
    /// Why the violations couldn't be read, which leaves none to export.
    var loadError: String?
    var isLoading = false

    /// Loads the violations stored for a workspace. `isLoading` is set by the time this returns, so that
    /// the form doesn't show a count of 0 first.
    @discardableResult
    func loadViolations(of workspaceId: UUID, from storage: any ViolationStorageProtocol) -> Task<Void, Never> {
        isLoading = true
        return Task {
            do {
                violations = try await storage.fetchViolations(filter: ViolationFilter(), workspaceId: workspaceId)
                loadError = nil
            } catch {
                violations = []
                loadError = "Couldn't load violations: \(error.localizedDescription)"
            }
            isLoading = false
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
