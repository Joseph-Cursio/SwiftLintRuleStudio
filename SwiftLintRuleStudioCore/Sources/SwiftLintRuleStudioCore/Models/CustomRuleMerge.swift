//
//  CustomRuleMerge.swift
//  SwiftLintRuleStudio
//
//  Which custom rules run once SwiftLint has merged several configurations, and which of those decided it.
//

/// Works out which custom rules run, as `RulesWrapper` in SwiftLint does.
///
/// Beneath an `only_rules`, `custom_rules` stands for the custom rules only at the moment SwiftLint reads a
/// config: it adds the name of each one that config defines to the list. From then on each name counts by itself,
/// so taking `custom_rules` out later leaves them running, and putting it in later starts none of those defined
/// before. While it is in the list, it does the same for each config merged after it.
nonisolated struct CustomRuleMerge {
    /// The custom rules that run, each with the position of the config that last turned it on.
    var running: [String: Int] { isBeneathOnlyRules || hasCustomRules ? named : [:] }
    /// The position of the config that decided whether any custom rule runs: the first to turn on one that still
    /// does, or else the last to stop them all. The first config merged where none ever ran.
    var decidedBy: Int { running.values.min() ?? stoppedBy }

    private var stoppedBy: Int
    private let isBeneathOnlyRules: Bool
    /// Whether `custom_rules` itself is on so far.
    private var hasCustomRules: Bool
    /// The custom rules on by name so far, as in ``running``.
    private var named: [String: Int]
    /// The custom rules defined so far. SwiftLint drops any other from a list, as no rule of that name exists.
    private var defined: Set<String>

    /// Merges `lists`, of which only those from `start` on matter, apart from the custom rules the others define.
    init(_ lists: [RuleLists], from start: Int) {
        let first = lists[start]
        // SwiftLint checks the names in the first config's lists only once it merges the next one.
        defined = lists.prefix(start + 2).reduce(into: []) { $0.formUnion($1.customRules) }
        isBeneathOnlyRules = first.only != nil
        var ruleIds: Set<String>
        if isBeneathOnlyRules {
            hasCustomRules = first.turnedOnByName.contains(RuleLists.customRulesId)
            ruleIds = first.turnedOnByName.intersection(defined)
            if hasCustomRules { ruleIds.formUnion(first.customRules) }
        } else {
            hasCustomRules = !first.disabled.contains(RuleLists.customRulesId)
            ruleIds = lists.reduce(into: []) { $0.formUnion($1.customRules) }
            ruleIds.subtract(first.disabled.intersection(defined))
        }
        named = Dictionary(uniqueKeysWithValues: ruleIds.map { ($0, start) })
        stoppedBy = start
        for position in lists.indices.dropFirst(start + 1) { merge(lists[position], at: position) }
    }

    private mutating func merge(_ next: RuleLists, at position: Int) {
        let ranAny = !running.isEmpty
        defined.formUnion(next.customRules)
        if isBeneathOnlyRules, hasCustomRules {
            for ruleId in next.customRules where named[ruleId] == nil { named[ruleId] = position }
        }
        for ruleId in next.turnedOnByName.intersection(defined) { named[ruleId] = position }
        for ruleId in next.disabled.intersection(defined) { named[ruleId] = nil }
        if next.turnedOnByName.contains(RuleLists.customRulesId) { hasCustomRules = true }
        if next.disabled.contains(RuleLists.customRulesId) { hasCustomRules = false }
        if ranAny, running.isEmpty { stoppedBy = position }
    }
}
