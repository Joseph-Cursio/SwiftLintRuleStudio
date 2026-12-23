//
//  RuleBrowserViewModel.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation
import Observation
import SwiftLintRuleStudioCore

/// Filter on whether a rule is on in this workspace's configuration.
///
/// Independent of `RuleTypeFilter`, so the two combine: "Disabled" with
/// "Default" lists the default rules this configuration turns off.
enum RuleStatusFilter: String, CaseIterable, Identifiable {
    case all
    case enabled
    case disabled

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: return "All"
        case .enabled: return "Enabled"
        case .disabled: return "Disabled"
        }
    }

    func matches(_ rule: Rule) -> Bool {
        switch self {
        case .all: true
        case .enabled: rule.isEnabled

        // Not enabled, whether disabled explicitly or never configured.
        case .disabled: !rule.isEnabled
        }
    }
}

/// Sort options for rules
enum SortOption: String, CaseIterable, Identifiable {
    case name
    case identifier
    case category

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .name: return "Name"
        case .identifier: return "Identifier"
        case .category: return "Category"
        }
    }
}

/// View model for the Rule Browser, managing search and filter state
@MainActor
@Observable
class RuleBrowserViewModel {
    var searchText: String = "" {
        didSet { updateFilteredRules() }
    }
    var selectedCategory: RuleCategory? {
        didSet { updateFilteredRules() }
    }
    var selectedStatus: RuleStatusFilter = .all {
        didSet { updateFilteredRules() }
    }
    var selectedType: RuleTypeFilter = .all {
        didSet { updateFilteredRules() }
    }
    /// The preset narrowing the list, if any. It combines with the other filters
    /// and stays on until turned off or cleared.
    private(set) var activePreset: RulePreset? {
        didSet { updateFilteredRules() }
    }
    var selectedSortOption: SortOption = .name {
        didSet { updateFilteredRules() }
    }

    var ruleRegistry: RuleRegistry {
        didSet { observeRulesChanges() }
    }
    private(set) var filteredRules: [Rule] = [] {
        didSet { listRows.show(filteredRules) }
    }
    /// `filteredRules` as the list shows them. Names arrive one by one after launch, and each can move a rule.
    private(set) var listRows = UnmovingRows<Rule>()

    // Multi-select / bulk operations
    var isMultiSelectMode: Bool = false
    var selectedRuleIds: Set<String> = Set()
    var bulkDiff: YAMLConfigurationEngine.ConfigDiff?
    /// The change `bulkDiff` shows, and the configuration it is to.
    private(set) var previewed: (change: BulkRuleChange, engine: any YAMLConfigurationEngineProtocol)?
    /// User-facing message when a bulk operation can't proceed (e.g. the
    /// `.swiftlint.yml` failed to load). `nil` when the last operation was clean.
    var bulkOperationError: String?
    /// What the preview says beside `bulkDiff`: the rules it leaves out, or that the file was edited under it.
    private(set) var bulkNote: String?

    init(ruleRegistry: RuleRegistry) {
        self.ruleRegistry = ruleRegistry
        updateFilteredRules()
        observeRulesChanges()
    }

    private func observeRulesChanges() {
        withObservationTracking {
            _ = ruleRegistry.rules
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.updateFilteredRules()
                self?.observeRulesChanges()
            }
        }
    }

    private func updateFilteredRules() {
        let allRules = ruleRegistry.rules
        var rules = allRules

        // Apply search filter
        if !searchText.isEmpty {
            let searchLower = searchText.lowercased().trimmingCharacters(in: .whitespaces)
            rules = rules.filter { rule in
                // Search in identifier (most reliable)
                rule.id.lowercased().contains(searchLower) ||
                // Search in name
                rule.name.lowercased().contains(searchLower) ||
                // Search in description (only if not "Loading...")
                (rule.description.lowercased() != "loading..." && rule.description.lowercased().contains(searchLower))
            }
        }

        // Apply category filter
        if let category = selectedCategory {
            rules = rules.filter { $0.category == category }
        }

        // Apply status and type filters
        rules = rules.filter { selectedStatus.matches($0) && selectedType.matches($0) }

        // Apply preset filter
        if let activePreset {
            let presetRuleIds = Set(activePreset.ruleIds)
            rules = rules.filter { presetRuleIds.contains($0.id) }
        }

        // Apply sorting
        switch selectedSortOption {
        case .name:
            rules.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        case .identifier:
            rules.sort { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }

        case .category:
            rules.sort { first, second in
                // Sort by category first, then by name within category
                if first.category.rawValue != second.category.rawValue {
                    return first.category.rawValue < second.category.rawValue
                }
                return first.name.localizedCaseInsensitiveCompare(second.name) == .orderedAscending
            }
        }

        filteredRules = rules
    }

    var categoryCounts: [RuleCategory: Int] {
        // Count rules in each category, respecting current filters (except category filter)
        var rules = ruleRegistry.rules

        // Apply search filter if active
        if !searchText.isEmpty {
            let searchLower = searchText.lowercased().trimmingCharacters(in: .whitespaces)
            rules = rules.filter { rule in
                rule.id.lowercased().contains(searchLower) ||
                rule.name.lowercased().contains(searchLower) ||
                (rule.description.lowercased() != "loading..." && rule.description.lowercased().contains(searchLower))
            }
        }

        // Apply status and type filters
        rules = rules.filter { selectedStatus.matches($0) && selectedType.matches($0) }

        // Apply preset filter if active
        if let activePreset {
            let presetRuleIds = Set(activePreset.ruleIds)
            rules = rules.filter { presetRuleIds.contains($0.id) }
        }

        return Dictionary(grouping: rules) { $0.category }
            .mapValues { $0.count }
    }

    func clearFilters() {
        searchText = ""
        selectedCategory = nil
        selectedStatus = .all
        selectedType = .all
        activePreset = nil
        // updateFilteredRules() will be called automatically via Combine
    }

    /// Whether any filter, or a preset, is narrowing the list.
    var hasActiveFilters: Bool {
        !searchText.isEmpty
            || selectedCategory != nil
            || selectedStatus != .all
            || selectedType != .all
            || activePreset != nil
    }

    /// Show only a preset's rules. Clears the other filters first so the whole
    /// preset is visible; they can then narrow it further.
    /// - Parameter preset: The preset to apply
    func applyPreset(_ preset: RulePreset) {
        searchText = ""
        selectedCategory = nil
        selectedStatus = .all
        selectedType = .all
        activePreset = preset
    }

    /// Stop filtering by preset, leaving the other filters as they are.
    func turnOffPreset() {
        activePreset = nil
    }

    // MARK: - Multi-Select Operations

    func toggleMultiSelect() {
        isMultiSelectMode.toggle()
        if !isMultiSelectMode {
            selectedRuleIds.removeAll()
            bulkDiff = nil
        }
    }

    func toggleRuleSelection(_ ruleId: String) {
        if selectedRuleIds.contains(ruleId) {
            selectedRuleIds.remove(ruleId)
        } else {
            selectedRuleIds.insert(ruleId)
        }
    }

    func selectAllFiltered() {
        selectedRuleIds = Set(filteredRules.map(\.id))
    }

    func clearSelection() {
        selectedRuleIds.removeAll()
    }

    // MARK: - Bulk Operations

    func enableSelectedRules(yamlEngine: any YAMLConfigurationEngineProtocol) {
        preview(BulkRuleChange(action: .turnOn, ruleIds: selectedRuleIds), in: yamlEngine)
    }

    func disableSelectedRules(yamlEngine: any YAMLConfigurationEngineProtocol) {
        preview(BulkRuleChange(action: .turnOff, ruleIds: selectedRuleIds), in: yamlEngine)
    }

    func setSeverityForSelected(_ severity: Severity, yamlEngine: any YAMLConfigurationEngineProtocol) {
        preview(BulkRuleChange(action: .setSeverity(severity), ruleIds: selectedRuleIds), in: yamlEngine)
    }

    /// Toggle a single rule's enabled/disabled state and show a diff preview.
    func toggleRule(_ rule: Rule, yamlEngine: any YAMLConfigurationEngineProtocol) {
        // Temporarily select just this rule and reuse the existing bulk machinery.
        let previousSelection = selectedRuleIds
        selectedRuleIds = [rule.id]
        if rule.isEnabled {
            disableSelectedRules(yamlEngine: yamlEngine)
        } else {
            enableSelectedRules(yamlEngine: yamlEngine)
        }
        selectedRuleIds = previousSelection
    }

    /// Shows what `change` does to the configuration, or records a user-facing message saying why it can't be
    /// made, so that the button doesn't silently do nothing.
    private func preview(_ change: BulkRuleChange, in yamlEngine: any YAMLConfigurationEngineProtocol) {
        do {
            try yamlEngine.load()
        } catch {
            bulkOperationError = "Couldn't read the SwiftLint configuration. \(error.localizedDescription)"
            return
        }
        bulkOperationError = nil
        bulkNote = nil
        do {
            var config = yamlEngine.getConfig()
            let note = try change.apply(to: &config, rules: ruleRegistry.rules)
            previewed = (change, yamlEngine)
            show(yamlEngine.generateDiff(proposedConfig: config), note: note)
        } catch {
            bulkOperationError = error.localizedDescription
        }
    }

    func show(_ diff: YAMLConfigurationEngine.ConfigDiff, note: String?) {
        bulkNote = note
        bulkDiff = diff
    }
}
