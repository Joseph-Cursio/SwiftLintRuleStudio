//
//  RuleEnablement.swift
//  SwiftLintRuleStudio
//
//  The rules a config turns on
//

/// What one config turns on, worked out once for many rules. ``RuleEnablementResolver/isRuleEnabled(_:config:)``
/// is this for a single rule, and has the order of precedence.
nonisolated struct RuleEnablement {
    private let settings: [String: RuleConfiguration]
    private let lists: RuleListSequence

    init(_ config: YAMLConfigurationEngine.YAMLConfig) {
        let normalized = config.normalizedRuleLists()
        settings = normalized.rules
        lists = normalized.ruleListSequence
    }

    func isEnabled(_ rule: Rule) -> Bool {
        if !lists.isBeneathOnlyRules, settings[rule.id]?.enabled == false {
            return false
        }
        return lists.run(rule.id, kind: RuleListKind(rule))
    }
}
