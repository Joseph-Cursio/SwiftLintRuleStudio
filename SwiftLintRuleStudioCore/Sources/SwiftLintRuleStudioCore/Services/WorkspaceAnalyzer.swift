//
//  WorkspaceAnalyzer.swift
//  SwiftLintRuleStudio
//
//  Background analysis engine that runs SwiftLint and tracks violations
//

import Combine
import Foundation
import LintStudioCore
import SwiftLintCLISeam

/// Abstraction over the workspace analysis engine so callers — and tests — can
/// depend on the analyze capability without binding to the concrete class or
/// subclassing it to provide a test double.
@MainActor
public protocol WorkspaceAnalyzerProtocol: AnyObject {
    /// Whether an analysis is currently running.
    var isAnalyzing: Bool { get }
    /// Publishes changes to `isAnalyzing` so UI can react without observing the
    /// concrete `@Published` property through an existential.
    var isAnalyzingPublisher: AnyPublisher<Bool, Never> { get }
    /// Publishes how far the running analysis has got, or nil when none is running.
    var progressPublisher: AnyPublisher<AnalysisProgress?, Never> { get }
    /// Analyze a workspace for violations.
    func analyze(workspace: Workspace, configPath: URL?) async throws -> AnalysisResult
}

/// Service for analyzing workspaces with SwiftLint
@MainActor
public class WorkspaceAnalyzer: ObservableObject, WorkspaceAnalyzerProtocol {

    // MARK: - Properties

    @Published public var isAnalyzing: Bool = false
    @Published public var currentProgress: AnalysisProgress?
    @Published public var lastAnalysisResult: AnalysisResult?

    /// Publishes changes to `isAnalyzing` for protocol-based subscribers.
    public var isAnalyzingPublisher: AnyPublisher<Bool, Never> {
        $isAnalyzing.eraseToAnyPublisher()
    }

    /// Publishes changes to `currentProgress` for protocol-based subscribers.
    public var progressPublisher: AnyPublisher<AnalysisProgress?, Never> {
        $currentProgress.eraseToAnyPublisher()
    }

    public let swiftLintCLI: SwiftLintCLIProtocol
    public let violationStorage: ViolationStorageProtocol
    public let fileTracker: FileTracker
    private let remoteConfigFetches: RemoteConfigFetches
    // The in-flight analyze() call, so that cancelAnalysis() can reach it even
    // though analyze() returns a value.
    private var pendingAnalysis: Task<AnalysisResult, any Error>?

    /// The clock this analyzer reads.
    ///
    /// `ImpactSimulator` — the other service that runs SwiftLint and builds `Violation`s from its
    /// JSON — has taken a `DateProvider` since it was written, and `DateProvider`'s own
    /// documentation names `completedAt` and `detectedAt` as the fields it exists for. This one
    /// read `Date.now` inline in four places, so the two halves of the package disagreed about
    /// whether the clock is an input.
    let now: DateProvider

    // MARK: - Initialization

    public init(
        swiftLintCLI: SwiftLintCLIProtocol,
        violationStorage: ViolationStorageProtocol,
        fileTracker: FileTracker? = nil,
        remoteConfigFetches: RemoteConfigFetches = RemoteConfigFetches(),
        now: DateProvider = .system
    ) {
        self.swiftLintCLI = swiftLintCLI
        self.violationStorage = violationStorage
        self.remoteConfigFetches = remoteConfigFetches
        self.now = now

        // Create file tracker with cache in app support directory
        if let providedTracker = fileTracker {
            self.fileTracker = providedTracker
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let cacheDir = appSupport.appendingPathComponent("SwiftLintRuleStudio", isDirectory: true)
            try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            let cacheURL = cacheDir.appendingPathComponent("file_tracker_cache.json")
            self.fileTracker = FileTracker(cacheURL: cacheURL)
        }
    }

    /// Analyze a workspace for violations
    /// - Parameters:
    ///   - workspace: The workspace to analyze
    ///   - configPath: Optional path to SwiftLint configuration file
    /// - Returns: Analysis result with violations
    public func analyze(
        workspace: Workspace,
        configPath: URL? = nil
    ) async throws -> AnalysisResult {
        cancelAnalysis()
        let startedAt = now()
        beginAnalysis()

        // Wrap the body in a Task so cancelAnalysis() can reach it externally.
        // The Task inherits @MainActor from this method's context.
        let task = Task<AnalysisResult, Error> {
            do {
                let actualConfigPath = self.resolveConfigPath(configPath, workspace: workspace)
                // One instant for the whole run. Every violation this pass finds was found by
                // this pass, and stamping them individually made that untrue by microseconds.
                let report = try await self.remoteConfigFetches.recording(in: workspace.path) {
                    try await self.runLintAndParse(
                        configPath: actualConfigPath,
                        workspacePath: workspace.path,
                        detectedAt: startedAt
                    )
                }
                let violations = report.violations
                // A run superseded by a newer analyze() (which cancels this one)
                // must not overwrite the newer run's stored results or UI state.
                try Task.checkCancellation()
                let configHash = try self.calculateConfigHash(configPath: configPath ?? workspace.configPath)
                try await self.violationStorage.storeViolations(violations, for: workspace.id)
                // A clean run stores no violations, so this is all that shows it finished.
                try await self.violationStorage.recordAnalysis(of: workspace.id, at: startedAt)
                try Task.checkCancellation()

                let result = self.makeResult(
                    violations: violations,
                    filesAnalyzed: Set(violations.map(\.filePath)).count,
                    startedAt: startedAt,
                    configHash: configHash,
                    warningThresholdError: report.warningThresholdError
                )
                self.finalizeAnalysisSuccess(result: result, violationsCount: violations.count)
                return result
            } catch {
                // Superseded — leave the newer run's state and results untouched. An in-process lint
                // can't be stopped, so it may end with an error of its own.
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                self.finalizeAnalysisFailure()
                throw WorkspaceAnalyzerError.analysisFailed(error.localizedDescription)
            }
        }

        // Keep the task so cancelAnalysis() can cancel it directly. By the time a superseded
        // run ends, a newer one is there in its place.
        pendingAnalysis = task
        defer {
            if pendingAnalysis == task {
                pendingAnalysis = nil
                // Cancelled by its caller: no newer run is there to say that this one ended.
                if task.isCancelled { finalizeAnalysisFailure() }
            }
        }

        // Also propagate cancellation if the *caller's* task is cancelled.
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// Analyze specific files incrementally
    /// Only analyzes files that have changed since last analysis
    public func analyzeFiles(
        _ filePaths: [URL],
        in workspace: Workspace,
        configPath: URL? = nil,
        onlyChanged: Bool = true
    ) async throws -> AnalysisResult {
        let startedAt = now()
        isAnalyzing = true

        let filesToAnalyze = resolveFilesToAnalyze(filePaths, onlyChanged: onlyChanged)
        guard !filesToAnalyze.isEmpty else {
            let result = makeResult(
                violations: [],
                filesAnalyzed: 0,
                startedAt: startedAt,
                configHash: nil
            )
            isAnalyzing = false
            return result
        }

        let lintStart = Date.now
        let filesToAnalyzeURLs = filesToAnalyze.map { URL(fileURLWithPath: $0) }
        let allViolations = try await ViolationSource.fingerprinting(
            analyzeBatches(
                filesToAnalyzeURLs,
                in: workspace,
                configPath: configPath,
                detectedAt: startedAt
            ),
            in: workspace.path,
            lintedSince: lintStart
        )

        try fileTracker.updateTracking(for: filesToAnalyze)
        try await violationStorage.storeViolations(allViolations, for: workspace.id)

        let result = makeResult(
            violations: allViolations,
            filesAnalyzed: filesToAnalyze.count,
            startedAt: startedAt,
            configHash: nil
        )

        lastAnalysisResult = result
        isAnalyzing = false
        return result
    }

    /// Analyze only changed files in workspace
    public func analyzeChangedFiles(
        in workspace: Workspace,
        configPath: URL? = nil
    ) async throws -> AnalysisResult {
        let swiftFiles = try findSwiftFiles(in: workspace.path)
        return try await analyzeFiles(
            swiftFiles,
            in: workspace,
            configPath: configPath,
            onlyChanged: true
        )
    }

    /// Cancel current analysis
    public func cancelAnalysis() {
        pendingAnalysis?.cancel()
        pendingAnalysis = nil
        isAnalyzing = false
        currentProgress = nil
    }
}
