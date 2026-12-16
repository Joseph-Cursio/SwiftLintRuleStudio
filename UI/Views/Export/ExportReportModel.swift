//
//  ExportReportModel.swift
//  SwiftLintRuleStudio
//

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
    var isLoading = false

    /// Gives `outputPath` the selected format's extension in place of another format's. A path
    /// with any other extension, or none, is the user's own choice and stays as it is.
    private func matchOutputPathToFormat() {
        let path = outputPath.lowercased()
        guard let current = ExportFormat.allCases.first(where: { path.hasSuffix(".\($0.fileExtension)") }),
              current != selectedFormat else { return }
        outputPath = outputPath.dropLast(current.fileExtension.count) + selectedFormat.fileExtension
    }
}
