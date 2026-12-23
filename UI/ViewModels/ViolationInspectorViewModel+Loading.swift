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
    func loadViolations(for workspaceId: UUID, workspace: Workspace? = nil) async throws {
        if self.workspaceId != workspaceId {
            warningThresholdError = nil
        }
        self.workspaceId = workspaceId
        if let workspace {
            self.currentWorkspace = workspace
        }

        var analysis: AnalysisResult?
        if let target = workspace ?? currentWorkspace,
           let analyzer = workspaceAnalyzer {
            subscribeToAnalyzer(analyzer)
            analysis = try? await analyzer.analyze(workspace: target, configPath: target.configPath)
        }

        try await showStoredViolations(for: workspaceId, after: analysis)
    }

    func refreshViolations() async throws {
        guard let workspaceId,
              let workspace = currentWorkspace,
              let analyzer = workspaceAnalyzer else {
            try await reloadViolationsFromStorage()
            return
        }

        let analysis = try await analyzer.analyze(workspace: workspace, configPath: workspace.configPath)
        // Not `loadViolations`: it analyzes too, and a refresh linted the workspace twice.
        try await showStoredViolations(for: workspaceId, after: analysis)
    }

    /// Shows the violations stored for `workspaceId`, badges the dock with the count of the open ones and
    /// announces that the analysis finished.
    ///
    /// `analysis` is nil when it failed or a newer one superseded it. The stored violations are
    /// then another analysis's, and so is the threshold error, which stays as it is.
    private func showStoredViolations(for workspaceId: UUID, after analysis: AnalysisResult?) async throws {
        let fetched = try await violationStorage.fetchViolations(
            filter: ViolationFilter(),
            workspaceId: workspaceId
        )
        // A newer load may have switched the active workspace while we awaited
        // analysis and the fetch; don't clobber its results with this stale load.
        guard self.workspaceId == workspaceId else { return }
        if let analysis {
            warningThresholdError = analysis.warningThresholdError
        }
        violations = fetched
        updateFilteredViolations()
        showDockBadge(dockBadgeLabel)
#if os(macOS)
        await postAnalysisCompleteNotification()
#endif
    }

    func clearViolations() {
        violations = []
        filteredViolations = []
        warningThresholdError = nil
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
        let fetched = try await violationStorage.fetchViolations(
            filter: ViolationFilter(),
            workspaceId: workspaceId
        )
        // As above: the user may have switched the workspace while we awaited the fetch.
        guard self.workspaceId == workspaceId else { return }
        violations = fetched
        updateFilteredViolations()
        showDockBadge(dockBadgeLabel)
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

#if os(macOS)
    func postAnalysisCompleteNotification() async {
        let content = UNMutableNotificationContent()
        content.title = "Analysis Complete"
        content.body = analysisCompleteMessage
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }
#endif
}
