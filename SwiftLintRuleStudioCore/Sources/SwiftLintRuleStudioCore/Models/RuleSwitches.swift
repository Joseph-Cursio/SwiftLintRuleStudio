//
//  RuleSwitches.swift
//  SwiftLintRuleStudio
//
//  Which rules a configuration's lists and settings switch on and off.
//

import Yams

/// The parts of one configuration that switch rules on and off, with every rule identifier
/// under its current name.
struct RuleSwitches {
    /// Set when `only_rules` lists anything; an empty list means default mode to SwiftLint.
    let only: Set<String>?
    let optIn: Set<String>
    let analyzer: Set<String>
    let disabled: Set<String>
    /// Rules with `enabled: false` in their settings block.
    let switchedOff: Set<String>
    let rules: [String: RuleConfiguration]
    /// `all` under `opt_in_rules` or `analyzer_rules` turns on every rule of that kind.
    let allOptIn: Bool
    let allAnalyzer: Bool

    init(_ config: YAMLConfigurationEngine.YAMLConfig) {
        // SwiftLint still reads the deprecated `enabled_rules` when `opt_in_rules` is absent, but not
        // beside one it can't read.
        let enabledRules = config.unreadNodes["opt_in_rules"] == nil ? config.passthroughNodes["enabled_rules"] : nil
        let optInList = config.optInRules ?? enabledRules?.sequence?.compactMap(\.string)
        let listedOptIn = Self.canonical(optInList)
        let listedAnalyzer = Self.canonical(config.analyzerRules)
        let listedOnly = Self.canonical(config.onlyRules)

        self.only = listedOnly.isEmpty ? nil : listedOnly
        self.optIn = listedOptIn.subtracting(["all"])
        self.analyzer = listedAnalyzer.subtracting(["all"])
        allOptIn = listedOptIn.contains("all")
        allAnalyzer = listedAnalyzer.contains("all")
        disabled = Self.canonical(config.disabledRules)
        rules = config.ruleSettings
        switchedOff = Set(rules.filter { !$0.value.enabled }.keys)
    }

    /// Every rule this configuration names.
    var named: Set<String> {
        optIn.union(analyzer).union(disabled).union(only ?? []).union(rules.keys)
    }

    /// The rules that run beneath an `only_rules`, counted, or nil without one: SwiftLint runs those of
    /// `analyzer_rules` as well.
    var onlyRulesText: String? {
        guard let only else { return nil }
        let count = only.union(analyzer).count
        let lists = analyzer.isEmpty ? "only_rules lists" : "only_rules and analyzer_rules list"
        return "the \(count) rule\(count == 1 ? "" : "s") that \(lists)"
    }

    /// Whether SwiftLint runs `ruleId`, by its precedence: `only_rules` (with `analyzer_rules`)
    /// decides alone; otherwise `disabled_rules` and `enabled: false` win over any list.
    func isOn(_ ruleId: String, kind: RuleListKind) -> Bool {
        if let only {
            return only.contains(ruleId) || analyzer.contains(ruleId)
        }
        if disabled.contains(ruleId) || switchedOff.contains(ruleId) {
            return false
        }
        switch kind {
        case .standard:
            return true

        case .optIn:
            return allOptIn || optIn.contains(ruleId)

        case .analyzer:
            return allAnalyzer || analyzer.contains(ruleId)
        }
    }

    /// The rule's current name. Only SwiftLint's own aliases count: a rule that was "replaced
    /// by" another but still exists stays a rule of its own.
    static func canonical(_ ruleId: String) -> String {
        SwiftLintDeprecations.currentName(of: ruleId)
    }

    private static func canonical(_ ruleIds: [String]?) -> Set<String> {
        Set((ruleIds ?? []).map(canonical))
    }
}

extension YAMLConfigurationEngine.YAMLConfig {
    /// Every rule this configuration names, under its current name.
    var namedRuleIds: Set<String> {
        RuleSwitches(self).named
    }

    /// The configuration SwiftLint takes from the file: an empty one if it ignores the file.
    var asSwiftLintReadsIt: Self {
        hasOnlyRulesConflict ? Self() : self
    }

    /// Each rule's settings under the rule's current name, whether they're written as a block, a
    /// list of levels or a bare severity. A config with blocks under both an old name and the
    /// current one is rejected by SwiftLint; here the current name's block wins.
    var ruleSettings: [String: RuleConfiguration] {
        var settings: [String: RuleConfiguration] = [:]
        for (key, configuration) in rules.merging(shorthandRules, uniquingKeysWith: { block, _ in block }) {
            let ruleId = RuleSwitches.canonical(key)
            if settings[ruleId] == nil || key == ruleId {
                settings[ruleId] = configuration
            }
        }
        return settings
    }

    /// Rules set with a value the engine keeps as an unmodelled key: a list of levels, or a
    /// severity on its own (`force_cast: error`). Keyed as written.
    var shorthandRules: [String: RuleConfiguration] {
        levelListRules.merging(bareSeverityRules) { levels, _ in levels }
    }

    /// Rules set with SwiftLint's list form of their levels — `type_body_length: [300, 400]`
    /// for a warning at 300 and an error at 400 — which the engine keeps as an unmodelled key.
    /// Keyed as written.
    private var levelListRules: [String: RuleConfiguration] {
        var settings: [String: RuleConfiguration] = [:]
        for (key, node) in passthroughNodes {
            guard let items = node.sequence, (1...2).contains(items.count) else { continue }
            let levels = items.compactMap(\.int)
            guard levels.count == items.count else { continue }
            let parameters = zip(["warning", "error"], levels).map { ($0, AnyCodable($1)) }
            settings[key] = RuleConfiguration(
                enabled: true,
                parameters: Dictionary(uniqueKeysWithValues: parameters)
            )
        }
        return settings
    }
}
