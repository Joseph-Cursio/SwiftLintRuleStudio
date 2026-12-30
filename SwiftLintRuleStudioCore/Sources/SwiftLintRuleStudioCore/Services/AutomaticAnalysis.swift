//
//  AutomaticAnalysis.swift
//  SwiftLintRuleStudio
//
//  Runs SwiftLint without being asked, so that the counts are of the rules as they are now
//

import Combine
import Foundation
import Observation

/// Analyzes the open workspace when it is opened, and after each change the app makes to its configuration.
///
/// It also knows whether the stored violations are the current ones, whoever started the last analysis, for the screens
/// that count them.
@MainActor
@Observable
public final class AutomaticAnalysis {
    /// What there is to say about the stored violations of the open workspace.
    public enum State: Equatable, Sendable {
        /// Nothing: they are from the last analysis, if there was one.
        case idle
        /// An analysis is about to replace them.
        case running
        /// The last analysis failed, for this reason, so they are from one before it.
        case failed(String)
    }

    /// Whether the stored violations are about to be replaced, or should have been.
    public var state: State {
        if isStarting || isAnalyzing { return .running }
        return failure.map(State.failed) ?? .idle
    }

    private var isStarting = false
    private var isAnalyzing = false
    private var failure: String?

    @ObservationIgnored private let analyzer: any WorkspaceAnalyzerProtocol
    @ObservationIgnored private let workspaceManager: WorkspaceManager
    @ObservationIgnored private let notifications: NotificationCenter
    @ObservationIgnored private var analyses = Set<AnyCancellable>()
    @ObservationIgnored private var changes = Set<AnyCancellable>()

    /// Follows what `analyzer` does. It starts nothing itself before ``start()``.
    public init(
        analyzer: any WorkspaceAnalyzerProtocol,
        workspaceManager: WorkspaceManager,
        notifications: NotificationCenter = .default
    ) {
        self.analyzer = analyzer
        self.workspaceManager = workspaceManager
        self.notifications = notifications
        analyzer.isAnalyzingPublisher
            .sink { [weak self] in self?.isAnalyzing = $0 }
            .store(in: &analyses)
        analyzer.outcomePublisher
            .sink { [weak self] in self?.record($0) }
            .store(in: &analyses)
    }

    /// From now on, analyzes each workspace that is opened, and the open one after each change to its configuration.
    /// The app calls this once, when it launches.
    public func start() {
        guard changes.isEmpty else { return }
        workspaceManager.workspaceOpened = { [weak self] in
            // The last one's.
            self?.failure = nil
            self?.analyze()
        }
        for change in [Notification.Name.ruleConfigurationDidChange, .configurationDidRestore] {
            notifications.publisher(for: change)
                // `@Sendable` keeps it off the main actor: Swift would stop the app if another thread called it.
                .sink { @Sendable [weak self] _ in Self.onMainActor { self?.analyze() } }
                .store(in: &changes)
        }
    }

    /// Analyzes the open workspace, unless an analysis with the settings it has now is under way.
    private func analyze() {
        guard workspaceManager.currentWorkspace != nil else { return }
        // Said at once, so that no screen shows the old counts as current until the task runs.
        isStarting = true
        Task {
            isStarting = false
            guard let workspace = workspaceManager.currentWorkspace else { return }
            // `record` hears how it went.
            _ = try? await analyzer.analyzeUnlessRunning(workspace: workspace, configPath: workspace.configPath)
        }
    }

    private func record(_ outcome: AnalysisOutcome) {
        guard outcome.workspaceID == workspaceManager.currentWorkspace?.id else { return }
        switch outcome.result {
        case .success: failure = nil
        case .failure(let error): failure = error.localizedDescription
        }
    }

    /// Runs `action` now on the main thread, where the app posts its notifications, or as soon as it can from another.
    nonisolated private static func onMainActor(_ action: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(action)
        } else {
            Task { @MainActor in action() }
        }
    }
}
