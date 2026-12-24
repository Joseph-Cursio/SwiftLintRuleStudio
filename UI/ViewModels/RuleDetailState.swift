//
//  RuleDetailState.swift
//  SwiftLintRuleStudio
//
//  What a rule's detail pane shows and edits
//

import SwiftLintRuleStudioCore

/// Whether a rule is on, and its settings: as the file has them, or as the pane shows them.
struct RuleDetailState: Equatable {
    var isEnabled: Bool
    var severity: Severity?
    /// Only what the file overrides, as ``RuleParameterValues`` has it. The defaults of the others are filled in where
    /// they're shown.
    var parameters: [String: AnyCodable]

    /// This state as edits to `original`, made to `latest` instead: whatever wasn't edited is as `latest`
    /// has it.
    func edits(to original: Self, appliedTo latest: Self) -> Self {
        let turnedOff = original.isEnabled && !isEnabled
        // Turning a rule off takes its settings out of the file, so edits to them go too.
        if turnedOff, !latest.isEnabled { return latest }

        var result = latest
        if isEnabled != original.isEnabled { result.isEnabled = isEnabled }
        if severity != original.severity { result.severity = severity }
        for name in Set(parameters.keys).union(original.parameters.keys)
        where parameters[name] != original.parameters[name] {
            result.parameters[name] = parameters[name]
        }
        return result
    }

    /// `rule` as SwiftLint runs it under `config`.
    static func reading(_ rule: Rule, from config: YAMLConfigurationEngine.YAMLConfig) -> Self {
        // A `parent_config` or `child_config` can have them too.
        let settings = config.settingsInEffect(of: rule.id)
        return Self(
            // Enablement follows SwiftLint's own precedence — see RuleEnablementResolver, which
            // the rule browser and the audit share so all three surfaces agree.
            isEnabled: RuleEnablementResolver.isRuleEnabled(rule, config: config),
            // Severity comes from the rule's own entry when it has one; a rule with no entry
            // falls back to its default. An entry with no explicit severity deliberately yields
            // nil rather than the default, so saving does not emit a severity the user never set.
            severity: settings == nil ? rule.defaultSeverity : settings?.severity,
            // Only overrides actually present in the files are stored; missing entries fall back
            // to defaults at display time via RuleParameterValues. Pre-filling defaults here
            // would cause generateDiff/applyEnabledRule to emit the full default block on save,
            // polluting the workspace YAML with redundant entries.
            parameters: RuleParameterValues(readFrom: settings).values
        )
    }
}
