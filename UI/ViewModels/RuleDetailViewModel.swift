//
//  RuleDetailViewModel.swift
//  SwiftLintRuleStudio
//
//  ViewModel for managing rule configuration and persistence
//

import Foundation
import Observation
import SwiftLintRuleStudioCore

// MARK: - Supporting Types

struct PendingRuleChanges {
    /// Whether the rule will be enabled once the changes are saved.
    let enabled: Bool
    let severity: Severity?
    var parameters: [String: AnyCodable]?
}

enum RuleConfigurationError: LocalizedError, Equatable {
    case noWorkspace
    case configLoadFailed
    case saveFailed
    /// Only the rule's settings were edited, and the file has the rule off.
    case settingsOfRuleThatIsOff(ruleName: String)

    var errorDescription: String? {
        switch self {
        case .noWorkspace:
            return "No workspace is open. Please open a workspace to configure rules."

        case .configLoadFailed:
            return "Failed to load configuration file."

        case .saveFailed:
            return "Failed to save configuration changes."

        case .settingsOfRuleThatIsOff(let ruleName):
            return "\(ruleName) is off in this configuration, and SwiftLint warns about settings for a rule "
                + "that is off. Turn the rule on to save your changes to its settings, or discard them."
        }
    }
}

@MainActor
@Observable
class RuleDetailViewModel {

    // MARK: - Properties

    var isEnabled: Bool
    var severity: Severity?
    /// The editor's RuleParameterEditor binds directly to this dictionary, so
    /// slider/toggle/textfield edits don't pass through updateParameter(...).
    /// The didSet keeps pendingChanges in sync with those out-of-band writes
    /// so the inline Discard/Save buttons enable as soon as the user touches a
    /// control. The isShowingState guard leaves that to show(_:) while it
    /// replaces all of the values.
    var parameterValues: [String: AnyCodable] = [:] {
        didSet {
            guard !isShowingState else { return }
            updatePendingChanges()
        }
    }
    var isSaving: Bool = false
    var saveError: Error?
    var pendingChanges: PendingRuleChanges?
    /// The config the workspace's own pulls in that the rule's settings come from, or nil if they are its own.
    private(set) var linkedSource: LinkedSettingsSource?

    // MARK: - Properties

    /// As the pane shows it, or last did: the registry can have a newer one when it is shown again.
    var rule: Rule
    /// The folder of the workspace the edits are for.
    let workspace: URL?
    var yamlEngine: (any YAMLConfigurationEngineProtocol)?

    /// The rule as last read from the file or saved to it. What differs from it is an edit.
    private var original: RuleDetailState

    /// Set while `show(_:)` replaces the values, which aren't edits then.
    private var isShowingState = false

    // MARK: - Initialization

    init(rule: Rule, workspace: URL? = nil, yamlEngine: (any YAMLConfigurationEngineProtocol)? = nil) {
        self.rule = rule
        self.workspace = workspace
        self.yamlEngine = yamlEngine

        // Initialize from rule's current state
        let state = RuleDetailState(
            isEnabled: rule.isEnabled,
            severity: rule.severity,
            parameters: RuleParameterValues(readFrom: RuleConfiguration(parameters: rule.configuredParameters)).values
        )
        self.original = state
        self.isEnabled = state.isEnabled
        self.severity = state.severity
        self.parameterValues = state.parameters
    }

    // MARK: - Public Methods

    /// Reads the rule from the workspace's configuration again, keeping the edits that aren't saved yet.
    ///
    /// When the file can't be read, SwiftLint goes by its defaults, and so does the pane, unless it has
    /// edits: those stay as they are until it can be read.
    func loadConfiguration() throws {
        guard let yamlEngine else { return }

        do {
            try yamlEngine.load()
        } catch {
            if pendingChanges == nil {
                linkedSource = nil
                adopt(.reading(rule, from: YAMLConfigurationEngine.YAMLConfig()))
            }
            throw error
        }
        let config = yamlEngine.getConfig()
        linkedSource = config.linkedSource(ofSettingsOf: rule.id)
        adopt(.reading(rule, from: config))
    }

    /// Update enabled state
    func updateEnabled(_ enabled: Bool) {
        isEnabled = enabled
        updatePendingChanges()
    }

    /// Update severity
    func updateSeverity(_ newSeverity: Severity) {
        severity = newSeverity
        updatePendingChanges()
    }

    /// Update a single parameter value
    func updateParameter(_ name: String, value: AnyCodable) {
        parameterValues[name] = value
        updatePendingChanges()
    }

    /// Get default parameter values from rule definition
    func defaultParameterValues() -> [String: AnyCodable] {
        guard let params = rule.parameters else { return [:] }
        var defaults: [String: AnyCodable] = [:]
        for param in params {
            defaults[param.name] = param.defaultValue
        }
        return defaults
    }

    /// Returns the subset of `parameterValues` that should be persisted to YAML:
    /// entries whose value differs from the parameter's default. Entries that
    /// match the default are stripped so the workspace YAML only contains real
    /// overrides, but for the levels SwiftLint reads together, and defaults that take the place
    /// of what a `parent_config` sets; see `YAMLConfig.optionsToWrite(_:of:severity:parameters:)`.
    func parametersToPersist() -> [String: AnyCodable] {
        let config = yamlEngine?.getConfig() ?? YAMLConfigurationEngine.YAMLConfig()
        return config.optionsToWrite(
            RuleParameterValues(values: parameterValues),
            of: rule.id,
            severity: severity,
            parameters: rule.parameters
        )
    }

    /// Generate diff for pending changes
    func generateDiff() -> YAMLConfigurationEngine.ConfigDiff? {
        guard let yamlEngine else { return nil }

        do {
            return yamlEngine.generateDiff(proposedConfig: try configurationToSave(in: yamlEngine))
        } catch {
            saveError = error
            return nil
        }
    }

    /// What a save would write, to review first. Throws where the save would be refused.
    func prepareSave() throws -> PreparedConfigChange {
        guard let diff = generateDiff() else {
            throw saveError ?? RuleConfigurationError.noWorkspace
        }
        // The edits are none any more once the file has them.
        return PreparedConfigChange(diff: diff, isNeeded: pendingChanges != nil) { [self] in
            try saveConfiguration()
        }
    }

    /// The configuration in the file as it is now, with the edits made to it. The preview and the save both use
    /// this, so what is shown is what is written.
    private func configurationToSave(
        in yamlEngine: any YAMLConfigurationEngineProtocol
    ) throws -> YAMLConfigurationEngine.YAMLConfig {
        // Everything the pane shows is written, so what wasn't edited has to be what the file has now.
        try loadConfiguration()
        guard isEnabled || original.isEnabled || pendingChanges == nil else {
            throw RuleConfigurationError.settingsOfRuleThatIsOff(ruleName: rule.name)
        }
        var config = yamlEngine.getConfig()
        try applyRuleChanges(to: &config)
        try yamlEngine.validate(config)
        return config
    }

    /// Save configuration changes
    func saveConfiguration() throws {
        guard let yamlEngine else {
            throw RuleConfigurationError.noWorkspace
        }

        isSaving = true
        defer { isSaving = false }

        do {
            let config = try configurationToSave(in: yamlEngine)
            try yamlEngine.save(config: config, createBackup: true)
            linkedSource = config.linkedSource(ofSettingsOf: rule.id)
            finalizeSaveSuccess()
        } catch {
            saveError = error
            throw error
        }
    }

    /// Cancel pending changes
    func cancelChanges() {
        show(original)
        // Without edits to keep, this shows what the file has now.
        try? loadConfiguration()
    }

    // MARK: - Private Methods

    /// What the pane shows. A default the file doesn't mention is left out: a setting changed and then changed
    /// back isn't an edit.
    private var shown: RuleDetailState {
        let defaults = defaultParameterValues()
        return RuleDetailState(
            isEnabled: isEnabled,
            severity: severity,
            parameters: parameterValues.filter { name, value in
                original.parameters[name] != nil || value != defaults[name]
            }
        )
    }

    private func show(_ state: RuleDetailState) {
        isShowingState = true
        isEnabled = state.isEnabled
        severity = state.severity
        parameterValues = state.parameters
        isShowingState = false
        updatePendingChanges()
    }

    /// Takes `latest` as what the file has, with the edits made so far on top of it.
    private func adopt(_ latest: RuleDetailState) {
        let edited = shown.edits(to: original, appliedTo: latest)
        original = latest
        show(edited)
    }

    private func updatePendingChanges() {
        guard shown != original else {
            pendingChanges = nil
            return
        }
        pendingChanges = PendingRuleChanges(
            enabled: isEnabled,
            severity: severity,
            parameters: parameterValues.isEmpty ? nil : parameterValues
        )
    }

    private func finalizeSaveSuccess() {
        original = shown
        pendingChanges = nil
        saveError = nil
        NotificationCenter.default.post(
            name: .ruleConfigurationDidChange,
            object: nil,
            userInfo: ["ruleId": rule.id]
        )
    }
}
