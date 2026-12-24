//
//  RuleDetailViewModel+ConfigMutation.swift
//  SwiftLintRuleStudio
//
//  Helpers that translate the view-model's in-memory state into the
//  workspace YAML mutations carried out by saveConfiguration().
//

import SwiftLintRuleStudioCore

extension RuleDetailViewModel {
    /// Throws when a `child_config` decides whether the rule runs, so that the change does
    /// nothing, or when turning the rule off would empty `only_rules`, which SwiftLint
    /// reads as no list at all — see `YAMLConfig.disableRules(_:kind:)`.
    func applyRuleChanges(to config: inout YAMLConfigurationEngine.YAMLConfig) throws {
        // First, since it can't be helped by another rule in only_rules, as an empty list can.
        try config.checkLinkedConfigs(allow: [rule], enabled: isEnabled)
        if isEnabled {
            applyEnabledRule(to: &config)
        } else {
            try applyDisabledRule(to: &config)
        }
    }

    func applyEnabledRule(to config: inout YAMLConfigurationEngine.YAMLConfig) {
        let current = config.settings(of: rule.id)
        var ruleConfig = current ?? RuleConfiguration(enabled: true)
        ruleConfig.enabled = true
        if let sev = severity {
            ruleConfig.severity = sev
        }
        let persistable = parametersToPersist()
        if !persistable.isEmpty {
            ruleConfig.parameters = persistable
        } else {
            // Drop any previously-persisted parameter overrides if the user
            // has reset everything back to defaults.
            ruleConfig.parameters = nil
        }
        // Settings that weren't edited stay as they're written, with their comments, also where the
        // file has a default that a save would leave out.
        if ruleConfig.severity != current?.severity
            || persistable != RuleParameterValues(readFrom: current).overrides(of: rule.parameters) {
            config.setSettings(ruleConfig, of: rule.id)
        }
        // The rule lists go through the shared routing, which knows only_rules: this
        // used to add an opt-in rule to opt_in_rules *and* only_rules, the combination
        // SwiftLint rejects (issue #83) — on every save, a parameter-only edit included.
        config.turnOnRule(rule.id, kind: RuleListKind(rule))
    }

    func applyDisabledRule(to config: inout YAMLConfigurationEngine.YAMLConfig) throws {
        // Opt-in and analyzer rules are disabled by absence from their lists, a
        // default rule by disabled_rules — or, under only_rules, by leaving it.
        try config.turnOffRules([rule.id]) { _ in RuleListKind(rule) }
    }
}
