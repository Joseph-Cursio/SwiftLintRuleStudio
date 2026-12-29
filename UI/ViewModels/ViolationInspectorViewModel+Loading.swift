//
//  ViolationInspectorViewModel+Loading.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Combine
import Foundation
#if os(macOS)
import AppKit
import SwiftLintRuleStudioCore
import UserNotifications
#endif

extension ViolationInspectorViewModel {
    static func postNotification(analysisCompleteMessage: String) async {
#if os(macOS)
        let content = UNMutableNotificationContent()
        content.title = "Analysis Complete"
        content.body = analysisCompleteMessage
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
#endif
    }

    func loadViolations(for workspaceId: UUID, workspace: Workspace? = nil) async throws {
        if self.workspaceId != workspaceId {
            warningThresholdError = nil
            problem = nil
        }
        self.workspaceId = workspaceId
        if let workspace {
            self.currentWorkspace = workspace
        }

        let run = startRun()
        var outcome: Result<AnalysisResult, any Error>?
        if let target = workspace ?? currentWorkspace,
           let analyzer = workspaceAnalyzer {
            subscribeToAnalyzer(analyzer)
            outcome = await analyze(target, with: analyzer)
        }

        try await showStoredViolations(for: workspaceId, after: outcome, run: run)
    }

    func refreshViolations() async throws {
        guard let workspaceId,
              let workspace = currentWorkspace,
              let analyzer = workspaceAnalyzer else {
            try await reloadViolationsFromStorage()
            return
        }

        let run = startRun()
        let outcome = await analyze(workspace, with: analyzer)
        // Not `loadViolations`: it analyzes too, and a refresh linted the workspace twice.
        // After a failure too: the analysis may have replaced the stored violations before it failed,
        // and a mark on one that is gone changes nothing.
        try await showStoredViolations(for: workspaceId, after: outcome, run: run)
        _ = try outcome.get()
    }

    /// Shows the violations stored for `workspaceId`, badges the dock with the count of the open ones and
    /// announces that the analysis finished.
    ///
    /// After an analysis that failed, or that a newer one superseded, the stored violations are another
    /// analysis's, and so is the threshold error, which stays as it is.
    private func showStoredViolations(
        for workspaceId: UUID,
        after outcome: Result<AnalysisResult, any Error>?,
        run: Int
    ) async throws {
        let fetched = try await readViolations(of: workspaceId)
        // A newer load may have switched the active workspace while we awaited
        // analysis and the fetch; don't clobber its results with this stale load.
        guard self.workspaceId == workspaceId else { return }
        show(fetched)

        // A newer run says how it went itself, and may have done so already.
        guard run == latestRun else { return }
        switch outcome {
        case .success(let analysis):
            warningThresholdError = analysis.warningThresholdError
            problem = nil
            await announceAnalysis(analysisCompleteMessage)

        case .failure(let error) where !(error is CancellationError):
            problem = .analysisFailed(error.localizedDescription)

        case .failure, nil:
            break
        }
    }

    private func startRun() -> Int {
        latestRun += 1
        return latestRun
    }

    private func analyze(
        _ workspace: Workspace,
        with analyzer: any WorkspaceAnalyzerProtocol
    ) async -> Result<AnalysisResult, any Error> {
        do {
            return .success(try await analyzer.analyze(workspace: workspace, configPath: workspace.configPath))
        } catch {
            return .failure(error)
        }
    }

    /// The stored violations of `workspaceId`. When they can't be read, the list is emptied and says why:
    /// what it held may be another workspace's.
    private func readViolations(of workspaceId: UUID) async throws -> [Violation] {
        do {
            return try await violationStorage.fetchViolations(filter: ViolationFilter(), workspaceId: workspaceId)
        } catch {
            if self.workspaceId == workspaceId {
                show([])
                problem = .unreadable(error.localizedDescription)
            }
            throw error
        }
    }

    private func show(_ fetched: [Violation]) {
        if case .unreadable = problem {
            problem = nil
        }
        violations = fetched
        updateFilteredViolations()
        showDockBadge(dockBadgeLabel)
    }

    func clearViolations() {
        violations = []
        filteredViolations = []
        warningThresholdError = nil
        problem = nil
        workspaceId = nil
        selectedViolationId = nil
        selectedViolationIds.removeAll()
        showDockBadge(nil)
    }

    /// Repaint the violation list from storage without re-running analysis. Used
    /// after a mark is put on or taken off — those are pure DB mutations, so re-linting the whole
    /// workspace just to reflect them would be wasteful (and, before the storage
    /// upsert, actively discarded the change).
    func reloadViolationsFromStorage() async throws {
        guard let workspaceId else { return }
        let fetched = try await readViolations(of: workspaceId)
        // As above: the user may have switched the workspace while we awaited the fetch.
        guard self.workspaceId == workspaceId else { return }
        show(fetched)
    }
}

private extension ViolationInspectorViewModel {
    func subscribeToAnalyzer(_ analyzer: any WorkspaceAnalyzerProtocol) {
        analyzer.isAnalyzingPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] analyzing in
                self?.isAnalyzing = analyzing
            }
            .store(in: &cancellables)
        analyzer.progressPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] progress in
                self?.analysisProgress = progress
            }
            .store(in: &cancellables)
    }
}
