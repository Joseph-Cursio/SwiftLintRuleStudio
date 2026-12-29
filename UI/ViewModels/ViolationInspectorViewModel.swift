//
//  ViolationInspectorViewModel.swift
//  SwiftLintRuleStudio
//
//  ViewModel for managing violation inspection state
//

import AppKit
import Combine
import Foundation
import Observation
import SwiftLintRuleStudioCore

@MainActor
@Observable
class ViolationInspectorViewModel {

    // MARK: - Properties

    var violations: [Violation] = []
    var filteredViolations: [Violation] = []
    var selectedViolationId: UUID? {
        didSet { syncSelectionFromSingle() }
    }
    var selectedViolationIds: Set<UUID> = [] {
        didSet { syncSelectionFromSet() }
    }
    var isAnalyzing: Bool = false
    /// How far the running analysis has got, when the backend can tell.
    var analysisProgress: AnalysisProgress?
    /// SwiftLint's message when the last analysis reached the workspace's `warning_threshold`.
    var warningThresholdError: String?
    /// Why the list is out of date or can't be read, until an analysis or a read succeeds.
    var problem: ViolationListProblem?
    /// Why the last mark wasn't saved, until the user has seen it.
    var markError: String?

    // Filter properties
    var searchText: String = "" {
        didSet { updateFilteredViolations() }
    }
    var selectedRuleIDs: Set<String> = [] {
        didSet { updateFilteredViolations() }
    }
    var selectedSeverities: Set<Severity> = [] {
        didSet { updateFilteredViolations() }
    }
    var selectedFiles: Set<String> = [] {
        didSet { updateFilteredViolations() }
    }
    var showSuppressedOnly: Bool = false {
        didSet { updateFilteredViolations() }
    }

    // Grouping and sorting
    var groupingOption: ViolationGroupingOption = .ungrouped {
        didSet { updateFilteredViolations() }
    }
    var sortOption: ViolationSortOption = .file {
        didSet { updateFilteredViolations() }
    }
    var sortOrder: ViolationSortOrder = .ascending {
        didSet { updateFilteredViolations() }
    }

    // Table column sort order (used by SwiftUI Table in non-grouped mode)
    var tableSortOrder: [KeyPathComparator<Violation>] = []

    // MARK: - Non-observed properties

    var violationStorage: ViolationStorageProtocol
    var workspaceAnalyzer: (any WorkspaceAnalyzerProtocol)?
    @ObservationIgnored var cancellables = Set<AnyCancellable>()
    var workspaceId: UUID?
    var currentWorkspace: Workspace?
    /// Puts a label on the app's icon in the Dock, or takes it off.
    @ObservationIgnored var showDockBadge: (String?) -> Void = { NSApp.dockTile.badgeLabel = $0 }
    /// Tells the user that an analysis finished, with what it found.
    @ObservationIgnored var announceAnalysis: (String) async -> Void = {
        await ViolationInspectorViewModel.postNotification(analysisCompleteMessage: $0)
    }
    /// The number of the last load or refresh that was started.
    @ObservationIgnored var latestRun = 0
    @ObservationIgnored var isInitialized = false
    @ObservationIgnored var isUpdatingSelection = false

    // MARK: - Initialization

    init(violationStorage: ViolationStorageProtocol, workspaceAnalyzer: (any WorkspaceAnalyzerProtocol)? = nil) {
        self.violationStorage = violationStorage
        self.workspaceAnalyzer = workspaceAnalyzer
        // Mark as initialized after all properties are set
        // This prevents didSet observers from running during initialization
        self.isInitialized = true
    }
}
