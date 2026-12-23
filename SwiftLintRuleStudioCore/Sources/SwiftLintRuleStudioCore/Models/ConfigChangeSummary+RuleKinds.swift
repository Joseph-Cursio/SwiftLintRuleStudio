//
//  ConfigChangeSummary+RuleKinds.swift
//  SwiftLintRuleStudio
//
//  Of which kind the rules are that two configurations name, and the custom rules to compare besides.
//

extension ConfigChangeSummary {
    /// The custom rules that can start or stop without a word of it elsewhere. That one file defines a rule itself
    /// and the other doesn't is a change to its `custom_rules`, which is listed; a linked config's isn't.
    static func unmentionedCustomRules(
        _ before: YAMLConfigurationEngine.YAMLConfig,
        _ after: YAMLConfigurationEngine.YAMLConfig
    ) -> Set<String> {
        let inBoth = before.customRuleIdsInReach.intersection(after.customRuleIdsInReach)
        let linked = before.linkedCustomRuleIds.union(after.linkedCustomRuleIds)
        return inBoth.union(linked.subtracting(before.customRuleIds).subtracting(after.customRuleIds))
    }

    /// The kind of each rule: the catalog's, or else the one the lists that name it are for.
    static func ruleKinds(
        _ before: YAMLConfigurationEngine.YAMLConfig,
        _ after: YAMLConfigurationEngine.YAMLConfig,
        knownRules: [Rule]
    ) -> (String) -> RuleListKind {
        let old = RuleSwitches(before)
        let new = RuleSwitches(after)
        let catalog = Dictionary(knownRules.map { ($0.id, RuleListKind($0)) }) { first, _ in first }
        return { ruleId in
            if let known = catalog[ruleId] { return known }
            if old.analyzer.contains(ruleId) || new.analyzer.contains(ruleId) { return .analyzer }
            if old.optIn.contains(ruleId) || new.optIn.contains(ruleId) { return .optIn }
            return .standard
        }
    }
}
