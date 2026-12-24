//
//  SimulationWorkspace+PartlyAppliedConfigs.swift
//  SwiftLintRuleStudio
//
//  Configs SwiftLint applies once more to some files and not to others.
//

extension SimulationWorkspace {
    /// Stops the simulation of `ruleId` where one of ``WorkspaceMirrorPlan/partlyAppliedConfigs`` may turn it off.
    func checkPartlyAppliedConfigs(for ruleId: String) throws {
        for config in configs {
            guard let source = config.partlyAppliedSource,
                  config.turnsOff(ruleId, customRuleIds: customRuleIds) else { continue }
            throw MirrorUnsupportedSetupError.appliedToSome(source)
        }
    }
}

extension SimulationWorkspace.ConfigEntry {
    /// Whether the config may keep `ruleId` from running, by its lists. `customRuleIds` are the custom rules there are.
    func turnsOff(_ ruleId: String, customRuleIds: Set<String>) -> Bool {
        let rule = SwiftLintDeprecations.currentName(of: ruleId)
        func names(_ list: [String]?) -> Set<String> { Set((list ?? []).map(SwiftLintDeprecations.currentName(of:))) }
        let disabled = names(original.disabledRules)
        guard disabled.isDisjoint(with: [rule, "all"]) else { return true }
        if customRuleIds.contains(ruleId), disabled.contains(RuleLists.customRulesId) { return true }
        if ruleId == RuleLists.customRulesId, !disabled.isDisjoint(with: customRuleIds) { return true }
        let only = names(original.onlyRules)
        return !only.isEmpty && only.isDisjoint(with: [rule, "all"])
    }
}
