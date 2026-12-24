//
//  YAMLConfigurationEngine.YAMLConfig+RuleRename.swift
//  SwiftLintRuleStudio
//
//  Renaming a rule identifier everywhere a configuration names it
//

import Yams

public extension YAMLConfigurationEngine.YAMLConfig {

    /// Every rule id the configuration names, as written, including rule keys whose value the
    /// engine does not model and keeps only as a passthrough node, such as the severity shorthand
    /// `redundant_self_in_closure: error`. `ruleIds` leaves those out, and `namedRuleIds` reads
    /// every alias as its current name; the compatibility check and the migration need the old
    /// names, or a renamed rule is never reported or renamed.
    var ruleIdsAsWritten: Set<String> {
        ruleIds.union(unmodeledRuleKeys)
    }

    /// The names among ``ruleIdsAsWritten`` that SwiftLint reads as a rule of its own, now or once: all
    /// but the entries in the file's lists that name a rule defined under `custom_rules`, in the file or in
    /// one it pulls in with `parent_config` or `child_config` (``customRuleIdsInReach``). A name
    /// SwiftLint has given up is free to use again, so with a custom rule `valid_docs` the entry in
    /// `disabled_rules` is what keeps that rule off. An old name it still reads as an alias isn't free:
    /// `variable_name` in a list is `identifier_name`, even beside a custom rule called that. Nor does a
    /// custom rule make its name a key of its own: SwiftLint calls `valid_docs: error` invalid all the same.
    var builtInRuleIdsAsWritten: Set<String> {
        ruleIdsAsWritten
            .subtracting(customRuleIdsInReach.filter { SwiftLintDeprecations.ruleAliases[$0] == nil })
            .union(rules.keys)
            .union(unmodeledRuleKeys)
    }

    /// Rule keys whose value the engine does not model, held only as passthrough nodes:
    /// every passthrough key that is not one of SwiftLint's own top-level options.
    internal var unmodeledRuleKeys: Set<String> {
        Set(passthroughNodes.keys.filter { !YAMLConfigurationEngine.reservedTopLevelKeys.contains($0) })
    }

    /// Renames rule `oldId` to `newId` in the rule configurations and in all four rule lists.
    ///
    /// A rule's configuration is either modeled in `rules` or, when the engine cannot model its
    /// value (`redundant_self_in_closure: error`), held as a passthrough node; both are renamed.
    /// When only the old id is configured, its configuration takes the new name in place, keeping
    /// its position in the file, its comment block and its scalar shorthand.
    ///
    /// When both are, SwiftLint rejects the file ("Multiple configurations found"), so the two
    /// merge into one entry under the new id: the old settings fill in what the new entry leaves
    /// unset, and the new id's value wins wherever both set a key. A severity shorthand counts as
    /// `severity: <level>`. The old key's comment block joins the new key's only when some old
    /// setting survives; an old value the engine cannot read is dropped with its comment.
    ///
    /// A list holding both ids keeps `newId` where it is and loses `oldId`, so no list repeats
    /// an id. The compatibility report's "Fix" and the migration assistant both rename here.
    mutating func renameRule(_ oldId: String, to newId: String) {
        guard oldId != newId else { return }
        let oldConfiguration = rules.removeValue(forKey: oldId)
        let oldNode = passthroughNodes.removeValue(forKey: oldId)
        let oldComment = comments.removeValue(forKey: oldId)
        if oldConfiguration != nil || oldNode != nil {
            var keepsOldComment = true
            if rules[newId] == nil, passthroughNodes[newId] == nil {
                rules[newId] = oldConfiguration
                passthroughNodes[newId] = oldNode
                if scalarShorthandRules.contains(oldId) { scalarShorthandRules.insert(newId) }
                writtenSeverities[newId] = writtenSeverities[oldId]
                if !keyOrder.contains(newId), let index = keyOrder.firstIndex(of: oldId) {
                    keyOrder[index] = newId
                }
            } else {
                let old = oldConfiguration ?? Self.severity(in: oldNode).map { RuleConfiguration(severity: $0) }
                keepsOldComment = old.map { mergeConfiguration($0, into: newId) } ?? false
            }
            if keepsOldComment, let oldComment {
                comments[newId] = comments[newId].map { $0 + "\n" + oldComment } ?? oldComment
            }
        }
        keyOrder.removeAll { $0 == oldId }
        scalarShorthandRules.remove(oldId)
        writtenSeverities[oldId] = nil
        disabledRules = Self.renaming(oldId, to: newId, in: disabledRules)
        optInRules = Self.renaming(oldId, to: newId, in: optInRules)
        analyzerRules = Self.renaming(oldId, to: newId, in: analyzerRules)
        onlyRules = Self.renaming(oldId, to: newId, in: onlyRules)
    }

    /// Folds `old` into the configuration `newId` already has, the new value winning wherever
    /// both set a key, and returns whether any old setting survived. A new entry that is a
    /// severity shorthand becomes `old` with that severity, and a quoted `"true"` or `"false"`, which sets nothing,
    /// becomes `old`; any other the engine cannot read is kept.
    private mutating func mergeConfiguration(_ old: RuleConfiguration, into newId: String) -> Bool {
        var merged: RuleConfiguration
        if let existing = rules[newId] {
            merged = existing
        } else if let severity = Self.severity(in: passthroughNodes[newId]) {
            merged = RuleConfiguration(enabled: old.enabled, severity: severity)
        } else if ["true", "false"].contains(passthroughNodes[newId]?.string) {
            merged = RuleConfiguration(enabled: old.enabled)
        } else {
            return false
        }
        var survived = false
        if merged.severity == nil, let severity = old.severity {
            merged.severity = severity
            survived = true
        }
        // SwiftLint would reject the whole entry for an option it can't read.
        for (key, value) in old.parameters ?? [:]
        where merged.parameters?[key] == nil && RuleOptionForm.of(key, in: newId)?.takes(value.value) != false {
            merged.parameters = (merged.parameters ?? [:]).merging([key: value]) { current, _ in current }
            survived = true
        }
        if survived {
            rules[newId] = merged
            // SwiftLint would reject what is added for a severity it can't read.
            if merged.severity == nil { writtenSeverities[newId] = nil }
            passthroughNodes.removeValue(forKey: newId)
        }
        return survived
    }

    /// The severity a `rule: error` shorthand sets, read as SwiftLint reads it.
    internal static func severity(in node: Node?) -> Severity? {
        node?.string.flatMap { Severity(rawValue: $0.lowercased()) }
    }

    /// `list` with `oldId` replaced by `newId` at its first occurrence, and every other
    /// occurrence of `oldId` dropped, as is `oldId` itself when `list` already holds `newId`.
    private static func renaming(_ oldId: String, to newId: String, in list: [String]?) -> [String]? {
        guard let list, list.contains(oldId) else { return list }
        var holdsNewId = list.contains(newId)
        return list.compactMap { ruleId in
            guard ruleId == oldId else { return ruleId }
            if holdsNewId { return nil }
            holdsNewId = true
            return newId
        }
    }
}
