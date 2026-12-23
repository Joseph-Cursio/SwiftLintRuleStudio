//
//  RuleSwitches.swift
//  SwiftLintRuleStudio
//
//  Which rules a configuration's lists and settings switch on and off.
//

import Yams

/// The parts of one configuration that switch rules on and off, with every rule identifier
/// under its current name. Those of the configs it pulls in count too, where it knows them.
struct RuleSwitches {
    private let lists: RuleListSequence
    /// Set when `only_rules` lists anything; an empty list means default mode to SwiftLint. The lists of a config
    /// read after the one it's in have added to it, and taken from it.
    let only: Set<String>?
    let optIn: Set<String>
    let analyzer: Set<String>
    /// Rules with `enabled: false` in their settings block.
    let switchedOff: Set<String>
    /// What SwiftLint goes by besides the lists.
    let settings: MergedSettings
    /// `all` under `opt_in_rules` or `analyzer_rules` turns on every rule of that kind.
    let allOptIn: Bool
    let allAnalyzer: Bool

    init(_ config: YAMLConfigurationEngine.YAMLConfig) {
        // SwiftLint still reads the deprecated `enabled_rules` when `opt_in_rules` is absent, but not
        // beside one it can't read.
        let enabledRules = config.unreadNodes["opt_in_rules"] == nil ? config.passthroughNodes["enabled_rules"] : nil
        let optInList = config.optInRules ?? enabledRules?.sequence?.compactMap(\.string)
        lists = config.linkedRules.around(RuleLists(config, optIn: optInList))

        optIn = Set(lists.effective.flatMap(\.optIn)).subtracting([RuleLists.all])
        analyzer = Set(lists.effective.flatMap(\.analyzer)).subtracting([RuleLists.all])
        allOptIn = lists.effective.contains(where: \.turnsOnEveryOptInRule)
        allAnalyzer = lists.effective.contains(where: \.turnsOnEveryAnalyzerRule)
        if lists.effective.count == 1 {
            only = lists.effective.first?.only
        } else {
            only = lists.isBeneathOnlyRules ? lists.namedAndRun : nil
        }
        settings = config.linkedSettings.around(config)
        switchedOff = Set(config.ruleSettings.filter { !$0.value.enabled }.keys)
    }

    /// Every rule this configuration names.
    var named: Set<String> {
        lists.named.union(settings.rules.keys)
    }

    /// The rules that run beneath an `only_rules`, counted, or nil without one: SwiftLint runs those of
    /// `analyzer_rules` as well.
    var onlyRulesText: String? {
        guard only != nil else { return nil }
        let count = countOfRules(lists.namedAndRun)
        let listNames = analyzer.isEmpty ? "only_rules lists" : "only_rules and analyzer_rules list"
        return "the \(count) rule\(count == 1 ? "" : "s") that \(listNames)"
    }

    /// How many rules run because `only_rules` lists them, or nil without one.
    var onlyRulesCount: Int? { only.map(countOfRules) }

    /// `custom_rules` is no rule itself, but stands for the custom rules that run.
    private func countOfRules(_ listed: Set<String>) -> Int {
        let notCounted = lists.rejectedCustomRules.union([RuleLists.customRulesId])
        return listed.subtracting(notCounted).union(lists.customRulesThatRun).count
    }

    /// Whether SwiftLint runs `ruleId`, by its precedence: `only_rules` (with `analyzer_rules`)
    /// decides alone; otherwise `disabled_rules` and `enabled: false` win over any list.
    func isOn(_ ruleId: String, kind: RuleListKind) -> Bool {
        if !lists.isBeneathOnlyRules, switchedOff.contains(ruleId) {
            return false
        }
        return lists.run(ruleId, kind: kind)
    }

    /// Whether SwiftLint runs `ruleId`, one of the custom rules in reach.
    func isCustomRuleOn(_ ruleId: String) -> Bool {
        lists.customRulesThatRun.contains(ruleId)
    }

    /// The rule's current name. Only SwiftLint's own aliases count: a rule that was "replaced
    /// by" another but still exists stays a rule of its own.
    static func canonical(_ ruleId: String) -> String {
        SwiftLintDeprecations.currentName(of: ruleId)
    }
}

extension YAMLConfigurationEngine.YAMLConfig {
    /// Every rule this configuration names, or a config it pulls in, under its current name.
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
