//
//  ViolationInspectorView.swift
//  SwiftLintRuleStudio
//
//  Main view for inspecting violations
//

import LintStudioUI
import SwiftLintRuleStudioCore
import SwiftUI

// MARK: - Type Aliases for Shared UI Components

typealias ViolationSummaryCard = SummaryCard
typealias ViolationGroupHeader = GroupHeader

enum ViolationExportScope: String {
    case filtered = "Filtered"
    case selected = "Selected"
}

enum ViolationExportFormat {
    case json
    case csv
}

struct ViolationInspectorView: View {
    @Environment(\.dependencies) var dependencies: DependencyContainer
    @Environment(\.appCapabilities) private var capabilities: Set<AppCapability>
    @State private var viewModel: ViolationInspectorViewModel

    init() {
        // Create temporary storage for initialization
        // Will be updated in onAppear with actual storage from dependencies
        // Use do-catch to handle initialization errors gracefully
        let tempStorage: ViolationStorageActor
        do {
            tempStorage = try ViolationStorageActor(useInMemory: true)
        } catch {
            // If initialization fails, log the error and create a fallback
            // This prevents crashes and allows the view to still render
            // Try to create a file-based storage as fallback
            if let fallbackStorage = try? ViolationStorageActor(useInMemory: false) {
                tempStorage = fallbackStorage
            } else {
                // Last resort: create in-memory storage again (should work after fix)
                // This will crash if there's a fundamental issue, but that's better than silent failure
                fatalError(
                    "Failed to initialize ViolationStorageActor: \(error). " +
                        "This indicates a critical database configuration issue."
                )
            }
        }
        _viewModel = State(initialValue: ViolationInspectorViewModel(violationStorage: tempStorage))
    }

#if DEBUG
    init(viewModel: ViolationInspectorViewModel) {
        _viewModel = State(initialValue: viewModel)
    }
#endif

    var body: some View {
        HSplitView {
            ViolationListPane(
                viewModel: viewModel,
                showsSuppressedCount: capabilities.contains(.suppressViolations)
            )
                .frame(minWidth: 450, idealWidth: 500, maxWidth: 800)
            detailPanel
        }
        .navigationTitle("Enabled Rule Violations")
        .onAppear(perform: handleAppear)
        .onChange(of: dependencies.workspaceManager.currentWorkspace, handleWorkspaceChange)
        .onChange(of: dependencies.workspaceManager.configFileMissing, handleConfigMissingChange)
        .onReceive(NotificationCenter.default.publisher(for: .violationInspectorRefreshRequested)) { _ in
            Task { try? await viewModel.refreshViolations() }
        }
        .toolbar { toolbarContent }
        .alert("The Change Wasn't Saved", isPresented: TestGuard.alertBinding(markErrorShown)) {
            Button("OK") { }
        } message: {
            Text(viewModel.markError ?? "")
        }
    }

    private var markErrorShown: Binding<Bool> {
        Binding(
            get: { viewModel.markError != nil },
            set: { if !$0 { viewModel.markError = nil } }
        )
    }

    private var detailPanel: some View {
        Group {
            if let selectedViolationId = viewModel.selectedViolationId,
               let violation = viewModel.filteredViolations.first(where: { $0.id == selectedViolationId }) {
                ViolationDetailView(
                    violation: violation,
                    onSuppress: { reason in
                        Task { try? await viewModel.suppressSelectedViolations(reason: reason) }
                    },
                    // Only the one shown: the reasons of others that are selected would go unseen.
                    onUnsuppress: {
                        Task { try? await viewModel.unsuppressViolations([violation.id]) }
                    },
                    onResolve: {
                        Task { try? await viewModel.resolveSelectedViolations() }
                    },
                    onReopen: {
                        Task { try? await viewModel.reopenViolations([violation.id]) }
                    }
                )
            } else {
                ViolationEmptyDetailView()
            }
        }
        .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        .layoutPriority(1)
    }

    private func handleAppear() {
        viewModel.violationStorage = dependencies.violationStorage
        viewModel.workspaceAnalyzer = dependencies.workspaceAnalyzer
        viewModel.isOpen = { [manager = dependencies.workspaceManager] in manager.currentWorkspace?.id == $0 }
        if let workspace = dependencies.workspaceManager.currentWorkspace {
            Task {
                try? await viewModel.loadViolations(for: workspace.id, workspace: workspace)
            }
        }
    }

    private func handleWorkspaceChange(_: Workspace?, _ newWorkspace: Workspace?) {
        if let workspace = newWorkspace {
            Task {
                try? await viewModel.loadViolations(for: workspace.id, workspace: workspace)
            }
        } else {
            Task { viewModel.clearViolations() }
        }
    }

    private func handleConfigMissingChange(_: Bool, _ isMissing: Bool) {
        guard !isMissing, let workspace = dependencies.workspaceManager.currentWorkspace else { return }
        Task {
            try? await viewModel.loadViolations(for: workspace.id, workspace: workspace)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            refreshButton
            exportMenu
            navigationButtons
            selectionMenu
            actionsMenu
        }
    }

    private func exportViolations(_ scope: ViolationExportScope, format: ViolationExportFormat) {
        Self.exportViolations(
            scope: scope,
            format: format,
            filtered: viewModel.filteredViolations,
            selectedIds: viewModel.selectedViolationIds
        )
    }

    private var refreshButton: some View {
        Button {
            Task { try? await viewModel.refreshViolations() }
        } label: {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
        .help("Refresh violations for this workspace")
        .accessibilityIdentifier("ViolationInspectorRefreshButton")
    }

    private var exportMenu: some View {
        Menu {
            SwiftUI.Section("Filtered") {
                Button("Export Filtered as JSON") { exportViolations(.filtered, format: .json) }
                Button("Export Filtered as CSV") { exportViolations(.filtered, format: .csv) }
            }
            SwiftUI.Section("Selected") {
                Button("Export Selected as JSON") { exportViolations(.selected, format: .json) }
                    .disabled(viewModel.selectedViolationIds.isEmpty)
                Button("Export Selected as CSV") { exportViolations(.selected, format: .csv) }
                    .disabled(viewModel.selectedViolationIds.isEmpty)
            }
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .help("Export violations as JSON or CSV")
    }

    private var navigationButtons: some View {
        Group {
            Button { viewModel.selectPreviousViolation() } label: {
                Label("Previous", systemImage: "chevron.left")
            }
            .keyboardShortcut(.leftArrow, modifiers: .command)
            .disabled(!viewModel.canSelectPreviousViolation)
            .help("Previous violation (⌘←)")
            .accessibilityIdentifier("ViolationInspectorPreviousButton")

            Button { viewModel.selectNextViolation() } label: {
                Label("Next", systemImage: "chevron.right")
            }
            .keyboardShortcut(.rightArrow, modifiers: .command)
            .disabled(!viewModel.canSelectNextViolation)
            .help("Next violation (⌘→)")
            .accessibilityIdentifier("ViolationInspectorNextButton")
        }
    }

    private var selectionMenu: some View {
        Menu {
            Button("Select All") { viewModel.selectAll() }
                .keyboardShortcut("a", modifiers: .command)
            Button("Clear Selection") { viewModel.deselectAll() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
        } label: {
            Label("Selection", systemImage: "checkmark.circle")
        }
        .disabled(viewModel.filteredViolations.isEmpty)
        .help("Select or deselect violations")
        .accessibilityIdentifier("ViolationInspectorSelectionMenu")
    }

    @ViewBuilder
    private var actionsMenu: some View {
        if !viewModel.selectedViolationIds.isEmpty {
            ViolationActionsMenu(
                selection: viewModel.selectedViolations,
                canSuppress: capabilities.contains(.suppressViolations),
                onSuppress: {
                    let suppressReason = "Suppressed via Violation Inspector"
                    Task { try? await viewModel.suppressSelectedViolations(reason: suppressReason) }
                },
                onUnsuppress: {
                    Task { try? await viewModel.unsuppressViolations(viewModel.selectedViolationIds) }
                },
                onResolve: {
                    Task { try? await viewModel.resolveSelectedViolations() }
                },
                onReopen: {
                    Task { try? await viewModel.reopenViolations(viewModel.selectedViolationIds) }
                }
            )
        }
    }
}
