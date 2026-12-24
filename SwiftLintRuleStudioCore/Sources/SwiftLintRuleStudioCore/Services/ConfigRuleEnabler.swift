//
//  ConfigRuleEnabler.swift
//  SwiftLintRuleStudio
//
//  Turning a rule on in a configuration, as Enable does.
//

/// The YAML mutation that turns a rule on: sets it enabled, gives it the options in
/// `parameterOverrides`, if any, in place of the file's, and routes it through the rule lists with
/// `YAMLConfig.turnOnRule(_:kind:)` — `only_rules` when the file has one, otherwise
/// `opt_in_rules` / `analyzer_rules` — so the mirror stays a file SwiftLint accepts. That
/// routing reads the rule's deprecated names as the rule, as SwiftLint does, so
/// `disabled_rules: [variable_name]` stops holding `identifier_name` off.
/// Preserves the config's `included:`/`excluded:` as loaded — relative paths resolve the same in
/// the mirror, and loading writes the rest to name their place there (see
/// `SimulationWorkspaceBuilder.mirrorExclusions(in:pulledIn:plan:)`).
enum ConfigRuleEnabler {

    static func enableRule(
        _ ruleId: String,
        in config: inout YAMLConfigurationEngine.YAMLConfig,
        isOptIn: Bool,
        isAnalyzer: Bool,
        parameterOverrides: [String: AnyCodable]? = nil
    ) {
        if let overrides = parameterOverrides {
            var settings = config.settingsInEffect(of: ruleId) ?? RuleConfiguration(enabled: true)
            settings.parameters = overrides.isEmpty ? nil : overrides
            config.replaceSettings(of: ruleId, with: settings)
        }
        config.turnOnRule(ruleId, kind: RuleListKind(isOptIn: isOptIn, isAnalyzer: isAnalyzer))
    }
}
