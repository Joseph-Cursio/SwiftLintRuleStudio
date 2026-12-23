//
//  YAMLConfigurationEngine.YAMLConfig+Options.swift
//  SwiftLintRuleStudio
//

import Yams

/// What a file sets besides its rules and paths, as a merge reads it. The engine keeps these
/// keys as passthrough nodes: it writes them back as they were, and models none of them.
extension YAMLConfigurationEngine.YAMLConfig {

    // MARK: - Custom rules

    nonisolated static let customRulesKey = "custom_rules"

    /// The names of the file's own rules, in its order, with those a YAML merge key (`<<: *shared`) brings in.
    var customRuleIds: [String] {
        customRuleEntries.map(\.name)
    }

    /// Those of them SwiftLint can read. To it no rule has the name of one without a `regex`.
    var readableCustomRuleIds: [String] {
        customRuleEntries.filter { entry in
            let settings = entry.value.mapping.map(Self.entriesWithMerged) ?? []
            return settings.contains { $0.name == "regex" && $0.value.string != nil }
        }
        .map(\.name)
    }

    /// `default_execution_mode` is among them in the file, but it's a setting for them all.
    private var customRuleEntries: [(name: String, value: Node)] {
        let entries = passthroughNodes[Self.customRulesKey]?.mapping.map(Self.entriesWithMerged) ?? []
        return entries.filter { $0.name != "default_execution_mode" }
    }

    /// What `mapping` holds, each key once, with the entries of the mappings it merges in place of each `<<`.
    private static func entriesWithMerged(_ mapping: Node.Mapping) -> [(name: String, value: Node)] {
        let own = Set(mapping.keys.compactMap(\.string))
        var seen: Set<String> = []
        return mapping.flatMap { key, value -> [(name: String, value: Node)] in
            guard let name = key.string else { return [] }
            guard name == "<<" else { return [(name, value)] }
            let merged = value.mapping.map { [$0] } ?? value.sequence?.compactMap(\.mapping) ?? []
            return merged.flatMap(entriesWithMerged).filter { !own.contains($0.name) }
        }
        .filter { seen.insert($0.name).inserted }
    }

    /// The names a list in the file can use for a custom rule: its own, and those of the configs it pulls in.
    var customRuleIdsInReach: Set<String> {
        linkedCustomRuleIds.union(customRuleIds)
    }

    /// Whether the file has no rule in it at all: none listed, configured in any form, or its own.
    var namesNoRules: Bool {
        ruleIdsAsWritten.isEmpty && customRuleIds.isEmpty
    }

    /// Adds the rules `other` defines to this file's own. One with the same name replaces it
    /// whole, as SwiftLint does with a child config's.
    ///
    /// Beneath an `only_rules`, a custom rule runs only if the list has its name or
    /// `custom_rules`, so the names join the opt-in rules, which then join the list
    /// (``normalizedRuleLists()``). An `other` with an `only_rules` has said already which run.
    mutating func takeCustomRules(from other: Self) {
        guard let imported = other.passthroughNodes[Self.customRulesKey]?.mapping, !imported.isEmpty else { return }
        if var own = passthroughNodes[Self.customRulesKey]?.mapping {
            for (name, rule) in imported { own[name] = rule }
            passthroughNodes[Self.customRulesKey] = .mapping(own)
        } else {
            passthroughNodes[Self.customRulesKey] = .mapping(imported)
        }
        let listed = (onlyRules ?? []) + (other.disabledRules ?? [])
        if usesOnlyRules, !other.usesOnlyRules, !listed.contains(Self.customRulesKey) {
            optInRules = (optInRules ?? []) + other.customRuleIds
        }
    }

    // MARK: - Options

    /// Options of `other` a merge leaves out, sorted: those that name a file. The file isn't
    /// imported along with the option, and a baseline lists another project's violations. A
    /// config on the web is the exception, since SwiftLint fetches it wherever it's named from.
    func optionsLeftOut(of other: Self) -> [String] {
        ["baseline", "child_config", "parent_config", "write_baseline"].filter { key in
            guard let node = other.passthroughNodes[key], node != passthroughNodes[key] else { return false }
            let names = node.string ?? ""
            let isRemoteConfig = key.hasSuffix("_config")
                && (names.hasPrefix("https://") || names.hasPrefix("http://"))
            return !isRemoteConfig
        }
    }

    /// Replaces each of SwiftLint's options that `other` sets, such as `warning_threshold`,
    /// apart from ``optionsLeftOut(of:)``.
    ///
    /// SwiftLint crashes on a file that is both `strict` and `lenient`, so turning one on turns
    /// the other off.
    mutating func takeOptions(from other: Self) {
        // `enabled_rules` is here only beside an `opt_in_rules`, where SwiftLint ignores it.
        let notTaken = Set(optionsLeftOut(of: other) + [Self.customRulesKey, "enabled_rules"])
        for (option, opposite) in [("strict", "lenient"), ("lenient", "strict")]
        where other.passthroughNodes[option]?.bool == true && passthroughNodes[opposite]?.bool == true {
            passthroughNodes[opposite] = nil
        }
        for (key, node) in other.passthroughNodes
        where YAMLConfigurationEngine.reservedTopLevelKeys.contains(key) && !notTaken.contains(key) {
            passthroughNodes[key] = node
        }
    }
}
