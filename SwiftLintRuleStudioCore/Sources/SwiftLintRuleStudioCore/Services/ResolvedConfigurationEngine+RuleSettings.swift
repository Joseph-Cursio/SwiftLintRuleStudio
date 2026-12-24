//
//  ResolvedConfigurationEngine+RuleSettings.swift
//  SwiftLintRuleStudio
//
//  The settings each rule gets from the configs that apply to a folder
//

extension ResolvedConfigurationEngine {
    /// Rule configuration (severity/params): a deeper layer overrides a shallower
    /// one; the overridden value is kept for "was …" diffs.
    ///
    /// Settings count however they're written: as a block, a number, a severity on
    /// its own (`force_cast: error`) or a list of levels (`line_length: [120, 200]`).
    ///
    /// SwiftLint applies a configuration keyed by an alias to the rule itself, so
    /// a child's `identifier_name:` overrides its parent's `variable_name:`. It
    /// refuses a file that configures one rule under both names; here the entry
    /// under the current name is kept.
    ///
    /// A value SwiftLint rejects, such as `force_cast: 130`, leaves what an earlier config sets as it is. Without
    /// one, it is shown as the file has it. A value such as `line_length:` with nothing after it sets the defaults.
    static func mergeRuleConfigurations(
        config: YAMLConfig,
        layer: ConfigLayer,
        into accumulator: inout Accumulator
    ) {
        let configured = accumulator.ruleConfigurations.keys.filter { !accumulator.rejectedSettings.contains($0) }
        let emptied = LinkedSettings.emptyRules(in: config.passthroughNodes).intersection(configured)
        let settings = config.ruleSettings.merging(emptied.map { ($0, RuleConfiguration()) }) { own, _ in own }
        for (rule, ruleConfiguration) in settings {
            let isTaken = emptied.contains(rule) || LinkedSettings.takes(ruleConfiguration, for: rule, in: config)
            let prior = configured.contains(rule) ? accumulator.ruleConfigurations[rule] : nil
            guard isTaken || prior == nil else { continue }
            if isTaken {
                accumulator.rejectedSettings.remove(rule)
            } else {
                accumulator.rejectedSettings.insert(rule)
            }
            accumulator.ruleConfigurations[rule] = ResolvedRuleConfiguration(
                identifier: rule,
                configuration: ruleConfiguration,
                setBy: layer,
                previousConfiguration: prior?.configuration,
                previousSetBy: prior?.setBy
            )
        }
    }
}
