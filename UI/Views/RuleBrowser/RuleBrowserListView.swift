//
//  RuleBrowserListView.swift
//  SwiftLintRuleStudio
//
//  Left panel of the rule browser: filter bar, rule list, bulk toolbar
//

import SwiftUI
#if os(macOS)
import AppKit
import SwiftLintRuleStudioCore
#endif

struct RuleBrowserListView: View {
    @Environment(\.dependencies) var dependencies: DependencyContainer
    @Bindable var viewModel: RuleBrowserViewModel
    @Binding var selectedRuleId: String?
    @State private var bulkSaveError: String?
    @State private var showBulkSaveError = false

    var body: some View {
        VStack(spacing: 0) {
            // Both of these were computed properties until the Computed Property View rule
            // reported them. Neither wanted extracting: each was a one-line alias for a `View`
            // this app already declares, so the identity boundary the rule asks for is already
            // the `RuleBrowserSearchAndFilters` and `BulkOperationToolbar` values themselves.
            RuleBrowserSearchAndFilters(
                searchText: Bindable(viewModel).searchText,
                selectedStatus: Bindable(viewModel).selectedStatus,
                selectedType: Bindable(viewModel).selectedType,
                selectedCategory: Bindable(viewModel).selectedCategory,
                selectedSortOption: Bindable(viewModel).selectedSortOption,
                categoryCounts: viewModel.categoryCounts
            )
            Divider()
            if viewModel.isMultiSelectMode {
                BulkOperationToolbar(
                    selectedCount: viewModel.selectedRuleIds.count,
                    onEnableAll: enableSelectedRules,
                    onDisableAll: disableSelectedRules,
                    onSetSeverity: setSeverityForSelected,
                    onPreview: {},
                    onClearSelection: {
                        viewModel.clearSelection()
                    }
                )
            }
            rulesListSection
        }
        .toolbar { toolbarContent }
        .sheet(item: Bindable(viewModel).bulkDiff) { diff in
            bulkDiffSheet(diff: diff)
        }
        .alert("Save Failed", isPresented: $showBulkSaveError) {
            Button("OK") { bulkSaveError = nil }
        } message: {
            Text(bulkSaveError ?? "")
        }
        // A bulk change refused before its preview — an unreadable file, a file SwiftLint
        // rejects, or a disable that would empty only_rules. Recorded on the view model
        // and, until now, never shown, so the button simply did nothing.
        .alert("Can't Change These Rules", isPresented: TestGuard.alertBinding(bulkOperationErrorShown)) {
            Button("OK") { viewModel.bulkOperationError = nil }
        } message: {
            Text(viewModel.bulkOperationError ?? "")
        }
    }

    private var bulkOperationErrorShown: Binding<Bool> {
        Binding(
            get: { viewModel.bulkOperationError != nil },
            set: { if !$0 { viewModel.bulkOperationError = nil } }
        )
    }

    @ViewBuilder
    private var rulesListSection: some View {
        if viewModel.filteredRules.isEmpty {
            RuleBrowserEmptyState(
                searchText: viewModel.searchText,
                selectedCategory: viewModel.selectedCategory,
                selectedStatus: viewModel.selectedStatus,
                selectedType: viewModel.selectedType,
                hasActivePreset: viewModel.activePreset != nil
            ) { viewModel.clearFilters() }
        } else if viewModel.isMultiSelectMode {
            List(selection: Bindable(viewModel).selectedRuleIds) {
                ForEach(viewModel.listRows.rows) { row in
                    RuleListItem(rule: row.element)
                        .tag(row.element.id)
                }
            }
            .listStyle(.sidebar)
        } else {
            List(selection: $selectedRuleId) {
                ForEach(viewModel.listRows.rows) { row in
                    RuleListItem(rule: row.element)
                        .tag(row.element.id)
                        .contextMenu { ruleContextMenu(for: row.element) }
                }
            }
            .listStyle(.sidebar)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(action: viewModel.toggleMultiSelect) {
                Label(
                    viewModel.isMultiSelectMode ? "Exit Multi-Select" : "Multi-Select",
                    systemImage: viewModel.isMultiSelectMode
                        ? "checklist.checked" : "checklist"
                )
            }
            .help(
                viewModel.isMultiSelectMode
                    ? "Stop selecting rules" : "Select multiple rules to change them together"
            )
            .accessibilityIdentifier("RuleBrowserMultiSelectButton")
        }
        ToolbarItem(placement: .primaryAction) {
            RulePresetPicker(activePreset: viewModel.activePreset, onTurnOff: viewModel.turnOffPreset) { preset in
                viewModel.applyPreset(preset)
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button(action: viewModel.clearFilters) {
                Label("Clear Filters", systemImage: "xmark.circle")
            }
            .disabled(!viewModel.hasActiveFilters)
            .help("Clear the search and filters")
            .accessibilityIdentifier("RuleBrowserClearFiltersButton")
        }
    }

    private func bulkDiffSheet(diff: YAMLConfigurationEngine.ConfigDiff) -> some View {
        ConfigDiffPreviewView(
            diff: diff,
            ruleName: "\(viewModel.selectedRuleIds.count) rules",
            note: viewModel.bulkNote,
            configPath: dependencies.workspaceManager.currentWorkspace?.configPath
        ) {
            do {
                try viewModel.saveBulkChanges()
            } catch is OutdatedPreviewError {
                // The preview is still up, and says so.
            } catch {
                // Close the preview first: the alert can't appear over the sheet.
                viewModel.bulkDiff = nil
                bulkSaveError = error.localizedDescription
                showBulkSaveError = true
            }
        } onCancel: {
            viewModel.bulkDiff = nil
        }
    }

    @ViewBuilder
    private func ruleContextMenu(for rule: Rule) -> some View {
        Button(rule.isEnabled ? "Disable Rule" : "Enable Rule") {
            if let engine = currentYAMLEngine {
                viewModel.toggleRule(rule, yamlEngine: engine)
            }
        }
        Button("Copy Rule Identifier") {
#if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(rule.id, forType: .string)
#endif
        }
        Divider()
        Button("Simulate Impact") {
            NotificationCenter.default.post(
                name: .simulateImpactRequested,
                object: nil,
                userInfo: ["ruleId": rule.id]
            )
        }
    }

    private var currentYAMLEngine: YAMLConfigurationEngine? {
        guard let workspace = dependencies.workspaceManager.currentWorkspace,
              let configPath = workspace.configPath else { return nil }
        return YAMLConfigurationEngine(configPath: configPath)
    }

    /// Enables the selected rules in the open configuration, if there is one.
    private func enableSelectedRules() {
        if let engine = currentYAMLEngine {
            viewModel.enableSelectedRules(yamlEngine: engine)
        }
    }

    /// Disables the selected rules in the open configuration, if there is one.
    private func disableSelectedRules() {
        if let engine = currentYAMLEngine {
            viewModel.disableSelectedRules(yamlEngine: engine)
        }
    }

    /// Sets `severity` on the selected rules in the open configuration, if there is one.
    private func setSeverityForSelected(_ severity: Severity) {
        if let engine = currentYAMLEngine {
            viewModel.setSeverityForSelected(severity, yamlEngine: engine)
        }
    }
}
