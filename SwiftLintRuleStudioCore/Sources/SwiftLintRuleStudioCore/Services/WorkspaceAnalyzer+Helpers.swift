//
//  WorkspaceAnalyzer+Helpers.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation
import LintStudioCore
import os
import SwiftLintCLISeam

/// What one lint of a workspace reported.
public struct ParsedLintReport: Sendable {
    /// The violations in the workspace's files.
    public let violations: [Violation]
    /// The message of the error SwiftLint adds, with no file, when the warnings reach
    /// `warning_threshold`; nil when they don't.
    public let warningThresholdError: String?
}

public extension WorkspaceAnalyzer {
    /// Marks the analyzer as actively running and resets progress
    func beginAnalysis() {
        isAnalyzing = true
        currentProgress = AnalysisProgress(
            currentFile: nil,
            filesProcessed: 0,
            totalFiles: nil,
            violationsFound: 0,
            isComplete: false
        )
    }

    /// Records a successful analysis result and marks progress complete
    func finalizeAnalysisSuccess(result: AnalysisResult, violationsCount: Int) {
        lastAnalysisResult = result
        currentProgress = AnalysisProgress(
            currentFile: nil,
            filesProcessed: violationsCount,
            totalFiles: violationsCount,
            violationsFound: violationsCount,
            isComplete: true
        )
        isAnalyzing = false
    }

    /// Clears progress and marks the analyzer as idle after a failure
    func finalizeAnalysisFailure() {
        isAnalyzing = false
        currentProgress = nil
    }

    /// Returns the effective config file path, falling back to the workspace default
    func resolveConfigPath(_ configPath: URL?, workspace: Workspace) -> URL? {
        let configPathToUse = configPath ?? workspace.configPath
        if let existingPath = configPathToUse,
           FileManager.default.fileExists(atPath: existingPath.path) {
            return existingPath
        }
        return nil
    }

    /// Runs SwiftLint, parses its JSON output and fingerprints the violations' lines, showing in
    /// `currentProgress` how many files the lint has finished, when the backend reports it.
    func runLintAndParse(
        configPath: URL?,
        workspacePath: URL,
        detectedAt: Date
    ) async throws -> ParsedLintReport {
        // Not `detectedAt`, since a test sets that clock and the file system goes by its own.
        let lintStart = OSAllocatedUnfairLock(initialState: Date.now)
        // The lint reports once per file, one report at a time, from whichever thread finished
        // it. The stream keeps the reports in order and, holding only the newest, never queues
        // more than the main actor can draw.
        let (reports, continuation) = AsyncStream.makeStream(
            of: LintProgress.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let display = Task {
            for await report in reports where !Task.isCancelled {
                updateProgress(
                    currentFile: nil,
                    filesProcessed: report.filesLinted,
                    totalFiles: report.totalFiles,
                    violationsFound: 0
                )
            }
        }
        // A superseded run's lint can't be stopped and keeps reporting; cancelling the display
        // keeps those reports off the newer run's progress.
        let lintData: Data
        do {
            lintData = try await withTaskCancellationHandler {
                defer { continuation.finish() }
                return try await swiftLintCLI.executeLintCommand(
                    configPath: configPath,
                    workspacePath: workspacePath,
                    // It may have waited for another lint. A file saved meanwhile was read as it is now.
                    onStart: { lintStart.withLock { $0 = .now } },
                    progress: { continuation.yield($0) }
                )
            } onCancel: {
                display.cancel()
            }
        } catch {
            display.cancel()
            throw error
        }
        // Drain the last report before the caller marks the analysis complete.
        await display.value
        let report = try parseReport(
            from: lintData, workspacePath: workspacePath, detectedAt: detectedAt
        )
        return ParsedLintReport(
            violations: await ViolationSource.fingerprinting(
                report.violations,
                in: workspacePath,
                lintedSince: lintStart.withLock { $0 }
            ),
            warningThresholdError: report.warningThresholdError
        )
    }

    /// Constructs an `AnalysisResult` from collected violations and timing data
    func makeResult(
        violations: [Violation],
        filesAnalyzed: Int,
        startedAt: Date,
        configHash: String?,
        warningThresholdError: String? = nil
    ) -> AnalysisResult {
        let completedAt = now()
        return AnalysisResult(
            violations: violations,
            filesAnalyzed: filesAnalyzed,
            duration: completedAt.timeIntervalSince(startedAt),
            startedAt: startedAt,
            completedAt: completedAt,
            configHash: configHash,
            warningThresholdError: warningThresholdError
        )
    }

    /// Filters file paths to only changed files when incremental analysis is requested
    func resolveFilesToAnalyze(_ filePaths: [URL], onlyChanged: Bool) -> [String] {
        let filePathStrings = filePaths.map(\.path)
        if onlyChanged {
            return fileTracker.getChangedFiles(from: filePathStrings)
        }
        return filePathStrings
    }

    /// Analyzes files in batches, updating progress between each batch
    func analyzeBatches(
        _ filesToAnalyzeURLs: [URL],
        in workspace: Workspace,
        configPath: URL?,
        detectedAt: Date
    ) async throws -> [Violation] {
        var allViolations: [Violation] = []
        let batchSize = 10

        for batchStart in stride(from: 0, to: filesToAnalyzeURLs.count, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, filesToAnalyzeURLs.count)
            let batch = Array(filesToAnalyzeURLs[batchStart..<batchEnd])
            updateProgress(
                currentFile: batch.first?.lastPathComponent,
                filesProcessed: batchStart,
                totalFiles: filesToAnalyzeURLs.count,
                violationsFound: allViolations.count
            )

            let lintData = try await swiftLintCLI.executeLintCommand(
                configPath: configPath ?? workspace.configPath,
                workspacePath: workspace.path
            )
            let violations = try parseReport(
                from: lintData, workspacePath: workspace.path, detectedAt: detectedAt
            ).violations
            let filteredViolations = filterViolations(
                violations,
                batch: batch,
                workspacePath: workspace.path
            )
            allViolations.append(contentsOf: filteredViolations)
        }

        return allViolations
    }

    /// Updates the current analysis progress snapshot
    func updateProgress(
        currentFile: String?,
        filesProcessed: Int,
        totalFiles: Int,
        violationsFound: Int
    ) {
        currentProgress = AnalysisProgress(
            currentFile: currentFile,
            filesProcessed: filesProcessed,
            totalFiles: totalFiles,
            violationsFound: violationsFound,
            isComplete: false
        )
    }

    /// Filters violations to only those whose file path matches the current batch
    func filterViolations(
        _ violations: [Violation],
        batch: [URL],
        workspacePath: URL
    ) -> [Violation] {
        let batchPaths = Set(batch.map(\.path))
        return violations.filter { violation in
            let fullPath = workspacePath.appendingPathComponent(violation.filePath).path
            return batchPaths.contains(fullPath)
        }
    }

    /// Recursively finds all `.swift` files in a directory, excluding build artifacts
    func findSwiftFiles(in directory: URL) throws -> [URL] {
        let fileManager = FileManager.default
        var swiftFiles: [URL] = []

        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        for case let fileURL as URL in enumerator {
            if DefaultExclusions.excludes(fileURL) {
                enumerator.skipDescendants()
                continue
            }

            if fileURL.pathExtension.lowercased() == "swift" {
                swiftFiles.append(fileURL)
            }
        }

        return swiftFiles
    }

    /// Parses SwiftLint JSON output into `Violation` models, and the `warning_threshold` error
    /// apart from them: it has no file to show, open or suppress.
    ///
    /// `detectedAt` is supplied rather than read, and is the same instant for every violation in
    /// one analysis. It used to be `Date.now` inside the loop, which gave each violation a
    /// different microsecond — and `ViolationInspectorViewModel` sorts by `detectedAt` with a
    /// file/line tie-break underneath, so that tie-break could never be reached. A list the user
    /// asked to see newest-first came back in whatever order the JSON happened to arrive.
    func parseReport(
        from data: Data, workspacePath: URL, detectedAt: Date
    ) throws -> ParsedLintReport {
        guard let jsonArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            if let string = String(data: data, encoding: .utf8),
               string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return ParsedLintReport(violations: [], warningThresholdError: nil)
            }
            throw WorkspaceAnalyzerError.invalidOutput("Could not parse SwiftLint JSON output")
        }

        var violations: [Violation] = []
        var warningThresholdError: String?
        // SwiftLint gives some files their real path in a workspace opened through a symlink.
        let workspaceFolders = LintReportDecoder.spellings(of: workspacePath.path).map { $0 + "/" }

        for jsonDict in jsonArray {
            if jsonDict["rule_id"] as? String == "warning_threshold", !(jsonDict["file"] is String) {
                warningThresholdError = jsonDict["reason"] as? String
                continue
            }
            guard let filePath = jsonDict["file"] as? String,
                  let line = jsonDict["line"] as? Int,
                  let ruleID = jsonDict["rule_id"] as? String ?? jsonDict["type"] as? String,
                  let severityString = jsonDict["severity"] as? String,
                  let message = jsonDict["reason"] as? String ?? jsonDict["message"] as? String else {
                continue
            }

            let severity = Severity(rawValue: severityString.lowercased()) ?? .warning
            let column = jsonDict["character"] as? Int

            let fullPath = URL(fileURLWithPath: filePath).path
            // A file outside the workspace, which `included` can name, keeps its whole path.
            let relativePath = workspaceFolders.first(where: fullPath.hasPrefix)
                .map { String(fullPath.dropFirst($0.count)) } ?? filePath

            let violation = Violation(
                ruleID: ruleID,
                filePath: relativePath,
                line: line,
                severity: severity,
                message: message,
                column: column,
                detectedAt: detectedAt
            )

            violations.append(violation)
        }

        return ParsedLintReport(violations: violations, warningThresholdError: warningThresholdError)
    }

    /// Computes a SHA-256 hash of the config file for change detection
    func calculateConfigHash(configPath: URL?) throws -> String? {
        guard let configPath,
              FileManager.default.fileExists(atPath: configPath.path) else {
            return nil
        }

        let data = try Data(contentsOf: configPath)
        return data.sha256()
    }
}
