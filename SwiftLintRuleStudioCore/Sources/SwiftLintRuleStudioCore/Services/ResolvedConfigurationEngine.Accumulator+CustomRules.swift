//
//  ResolvedConfigurationEngine.Accumulator+CustomRules.swift
//  SwiftLintRuleStudio
//
//  What the merged lists say about `custom_rules` and the rules it stands for.
//

extension ResolvedConfigurationEngine.Accumulator {
    /// Puts right what the lists say about custom rules, once every layer is merged.
    ///
    /// SwiftLint doesn't treat `custom_rules` as one rule among others. Beneath an `only_rules` it goes by the name
    /// of each custom rule, and `custom_rules` puts there only the names a config defines as SwiftLint merges it
    /// (``CustomRuleMerge``). So there `custom_rules` counts as on while a custom rule runs, whichever lists it is
    /// in, and each custom rule that runs is one of the rules. Without an `only_rules`, a custom rule that a list
    /// turns on is off all the same while `custom_rules` is.
    mutating func settleCustomRules() {
        let ruleLists = lists.map(\.lists)
        let customRules = ruleLists.reduce(into: Set()) { $0.formUnion($1.customRules) }
        leaveOutRejectedCustomRules(besides: customRules)
        guard only != nil || !customRules.isEmpty else { return }

        let start = ruleLists.lastIndex { $0.only != nil } ?? 0
        let merge = CustomRuleMerge(ruleLists, from: start)
        let running = merge.running
        for rule in customRules {
            // A list can't tell a custom rule from one of SwiftLint's own by the same name, which it turns on too.
            let isOnlyCustom = !ruleKinds.identifiers.contains(rule)
            if let position = running[rule], only != nil || isOnlyCustom {
                turnOn(rule, by: lists[position].layer)
            } else if running[rule] == nil, isOnlyCustom {
                turnOff(rule, by: only == nil ? disabled.layer(of: RuleLists.customRulesId) : nil)
            }
        }

        guard let whitelist = only?.rules else { return }
        let listed = customRules.filter(whitelist.contains)
        only?.customRules = listed
        let decidedBy = lists[merge.decidedBy].layer
        if !running.isEmpty {
            turnOn(RuleLists.customRulesId, by: decidedBy)
        } else if let layer = listed.min().flatMap(whitelist.layer(of:)) {
            // Only one with the name of a rule of SwiftLint's own, which counts in a list before the custom rule is
            // defined, and which `all` names.
            turnOn(RuleLists.customRulesId, by: layer)
        } else {
            // A config that lists it after the one that stopped them has no effect, which is what to show then.
            let listedAt = ruleLists.lastIndex { $0.turnedOnByName.contains(RuleLists.customRulesId) } ?? start
            let wereStopped = merge.decidedBy > start && listedAt <= merge.decidedBy
            turnOff(RuleLists.customRulesId, by: wereStopped ? decidedBy : nil)
        }
    }

    /// Takes each custom rule SwiftLint rejects out of the lists, unless another layer defines one it can use.
    private mutating func leaveOutRejectedCustomRules(besides customRules: Set<String>) {
        for (ruleLists, layer) in lists {
            // A list that has the name of one of SwiftLint's own rules means that one.
            let rejected = ruleLists.rejectedCustomRules.subtracting(customRules).subtracting(ruleKinds.identifiers)
            for rule in rejected where !disabled.contains(rule) {
                optIn.remove(rule)
                analyzer.remove(rule)
                only?.rules.remove(rule)
                rejectedCustomRules.insert(rule, setBy: layer)
            }
        }
    }

    /// Leaves `rule` on, as `layer` decided.
    private mutating func turnOn(_ rule: String, by layer: ConfigLayer) {
        disabled.remove(rule)
        guard only != nil else { return }
        only?.rules.insert(rule, setBy: layer)
        // An entry in a list of another layer's isn't what turned it on.
        if optIn.layer(of: rule)?.id != layer.id { optIn.remove(rule) }
        if analyzer.layer(of: rule)?.id != layer.id { analyzer.remove(rule) }
    }

    /// Leaves `rule` off: disabled by `layer`, or else without effect in the list that turns it on, if one does.
    private mutating func turnOff(_ rule: String, by layer: ConfigLayer?) {
        let listedBy = optIn.layer(of: rule) ?? analyzer.layer(of: rule) ?? only?.rules.layer(of: rule)
        optIn.remove(rule)
        analyzer.remove(rule)
        only?.rules.remove(rule)
        if let layer, listedBy != nil || only != nil {
            disabled.insert(rule, setBy: layer)
        } else if let listedBy {
            withoutEffect.insert(rule, setBy: listedBy)
        }
    }
}
