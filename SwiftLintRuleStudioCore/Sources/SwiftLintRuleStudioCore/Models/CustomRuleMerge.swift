//
//  CustomRuleMerge.swift
//  SwiftLintRuleStudio
//
//  Which custom rules run once SwiftLint has merged several configurations.
//

/// Works out which custom rules run, as `RulesWrapper` in SwiftLint does.
///
/// Beneath an `only_rules`, `custom_rules` stands for the custom rules only at the moment SwiftLint reads a
/// config: it adds the name of each one that config defines to the list. From then on each name counts by itself,
/// so taking `custom_rules` out later leaves them running, and putting it in later starts none.
nonisolated struct CustomRuleMerge {
    /// The custom rules that run.
    var running: Set<String> { isBeneathOnlyRules || hasCustomRules ? named : [] }

    private let isBeneathOnlyRules: Bool
    /// Whether `custom_rules` itself is on so far.
    private var hasCustomRules: Bool
    /// The custom rules on by name so far.
    private var named: Set<String>
    /// The custom rules defined so far. SwiftLint drops any other from a list, as no rule of that name exists.
    private var defined: Set<String>

    /// Merges `lists`, of which only those from `start` on matter, apart from the custom rules the others define.
    init(_ lists: [RuleLists], from start: Int) {
        let first = lists[start]
        // SwiftLint checks the names in the first config's lists only once it merges the next one.
        defined = lists.prefix(start + 2).reduce(into: []) { $0.formUnion($1.customRules) }
        isBeneathOnlyRules = first.only != nil
        if isBeneathOnlyRules {
            hasCustomRules = first.turnedOnByName.contains(RuleLists.customRulesId)
            named = first.turnedOnByName.intersection(defined)
            if hasCustomRules { named.formUnion(first.customRules) }
        } else {
            hasCustomRules = !first.disabled.contains(RuleLists.customRulesId)
            named = lists.reduce(into: []) { $0.formUnion($1.customRules) }
            named.subtract(first.disabled.intersection(defined))
        }
        for next in lists.dropFirst(start + 1) { merge(next) }
    }

    private mutating func merge(_ next: RuleLists) {
        defined.formUnion(next.customRules)
        if isBeneathOnlyRules, hasCustomRules { named.formUnion(next.customRules) }
        named.formUnion(next.turnedOnByName.intersection(defined))
        named.subtract(next.disabled.intersection(defined))
        if next.turnedOnByName.contains(RuleLists.customRulesId) { hasCustomRules = true }
        if next.disabled.contains(RuleLists.customRulesId) { hasCustomRules = false }
    }
}
