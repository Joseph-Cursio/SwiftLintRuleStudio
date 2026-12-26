//
//  LinkedRuleLists.swift
//  SwiftLintRuleStudio
//
//  What a file and the configs it pulls in say about which rules run.
//

/// What one configuration's lists say about a rule.
nonisolated enum RuleVerdict: Sendable {
    case runs, isOff
    /// Nothing: the configs before it decide, or else the rule's kind.
    case leavesOpen
}

/// The rule lists of one configuration, with every rule under its current name.
nonisolated struct RuleLists: Equatable, Sendable {
    /// Names every opt-in rule in `opt_in_rules`, and every analyzer rule in `analyzer_rules`. Beneath the file's
    /// own `only_rules` it names nothing.
    static let all = "all"
    /// Stands for every custom rule.
    static let customRulesId = YAMLConfigurationEngine.YAMLConfig.customRulesKey

    /// Nil in default mode, which an empty `only_rules` is too.
    let only: Set<String>?
    let disabled: Set<String>
    let optIn: Set<String>
    let analyzer: Set<String>
    /// The custom rules the configuration defines that a list can name. One named like a rule's deprecated alias
    /// SwiftLint takes for that rule there, and ``all`` for every opt-in rule.
    let customRules: Set<String>
    /// Those a list could name, but for settings SwiftLint can't use.
    let rejectedCustomRules: Set<String>
    /// Every custom rule the configuration defines with settings SwiftLint can use, whether or not a list can
    /// name it.
    let usableCustomRules: Set<String>

    @MainActor
    init(_ config: YAMLConfigurationEngine.YAMLConfig) {
        self.init(config, optIn: config.optInRules)
    }

    /// `optIn` in place of the config's own `opt_in_rules`.
    @MainActor
    init(_ config: YAMLConfigurationEngine.YAMLConfig, optIn optInRules: [String]?) {
        only = config.usesOnlyRules ? Self.currentNames(config.onlyRules) : nil
        disabled = Self.currentNames(config.disabledRules)
        optIn = Self.currentNames(optInRules)
        analyzer = Self.currentNames(config.analyzerRules)
        let nameable = Set(config.customRuleIds)
            .filter { $0 != Self.all && SwiftLintDeprecations.currentName(of: $0) == $0 }
        usableCustomRules = Set(config.usableCustomRuleIds)
        customRules = nameable.intersection(usableCustomRules)
        rejectedCustomRules = nameable.subtracting(customRules)
    }

    /// Every rule the lists name.
    var named: Set<String> {
        disabled.union(optIn).union(analyzer).union(only ?? []).subtracting([Self.all])
    }

    var turnsOnEveryOptInRule: Bool { only == nil && optIn.contains(Self.all) }
    var turnsOnEveryAnalyzerRule: Bool { only == nil && analyzer.contains(Self.all) }

    func verdict(on ruleId: String, kind: RuleListKind) -> RuleVerdict {
        let name = SwiftLintDeprecations.currentName(of: ruleId)
        if let only {
            return only.contains(name) || analyzer.contains(name) ? .runs : .isOff
        }
        if disabled.contains(name) { return .isOff }
        return turnsOn(name, kind: kind) ? .runs : .leavesOpen
    }

    /// SwiftLint reads `opt_in_rules` and `analyzer_rules` as one list, whatever the kind of a rule in them.
    /// `all` in `analyzer_rules` takes the place of the other entries there.
    private func turnsOn(_ name: String, kind: RuleListKind) -> Bool {
        optIn.contains(name)
            || turnsOnEveryOptInRule && kind == .optIn
            || (turnsOnEveryAnalyzerRule ? kind == .analyzer : analyzer.contains(name))
    }

    /// The rules the lists turn on by name.
    var turnedOnByName: Set<String> {
        guard let only else { return turnsOnEveryAnalyzerRule ? optIn : optIn.union(analyzer) }
        return only.union(analyzer)
    }

    private static func currentNames(_ rules: [String]?) -> Set<String> {
        Set((rules ?? []).map(SwiftLintDeprecations.currentName(of:)))
    }
}

/// The lists of several configurations, in the order SwiftLint merges them. The last one that says anything about
/// a rule decides whether it runs (`RulesWrapper.merged(with:)`): `only_rules` does for every rule, and the other
/// lists for those they name.
nonisolated struct RuleListSequence: Equatable, Sendable {
    /// From the last config with `only_rules`, which leaves nothing of those before it.
    let effective: ArraySlice<RuleLists>
    /// Every custom rule the configs define, those before ``effective`` included.
    let customRules: Set<String>
    /// Those that no config defines with settings SwiftLint can use, so that they never run.
    let rejectedCustomRules: Set<String>
    /// Every custom rule that a config defines with settings SwiftLint can use, whether or not a list can name it.
    let usableCustomRules: Set<String>
    /// Those of ``customRules`` that run.
    let customRulesThatRun: Set<String>

    init(_ lists: [RuleLists]) {
        effective = lists[(lists.lastIndex { $0.only != nil } ?? 0)...]
        customRules = lists.reduce(into: []) { $0.formUnion($1.customRules) }
        rejectedCustomRules = lists.reduce(into: Set()) { $0.formUnion($1.rejectedCustomRules) }
            .subtracting(customRules)
        usableCustomRules = lists.reduce(into: []) { $0.formUnion($1.usableCustomRules) }
        customRulesThatRun = customRules.isEmpty
            ? []
            : Set(CustomRuleMerge(lists, from: effective.startIndex).running.keys)
    }

    var isBeneathOnlyRules: Bool { effective.first?.only != nil }

    /// Every rule the lists name.
    var named: Set<String> {
        effective.reduce(into: []) { $0.formUnion($1.named) }
    }

    /// Those of them that run beneath an `only_rules`, where a rule needs no kind to run by name.
    var namedAndRun: Set<String> {
        named.filter { run($0, kind: .standard) }
    }

    /// Whether the rule runs. `custom_rules` does nothing itself: beneath an `only_rules` it counts as running
    /// while one of the custom rules does, whether or not the list still has `custom_rules`.
    func run(_ ruleId: String, kind: RuleListKind) -> Bool {
        if ruleId == RuleLists.customRulesId, isBeneathOnlyRules, !customRules.isEmpty {
            return !customRulesThatRun.isEmpty
        }
        return turnOn(ruleId, kind: kind)
    }

    /// Whether the lists leave the rule on, going by its name alone.
    func turnOn(_ ruleId: String, kind: RuleListKind) -> Bool {
        for lists in effective.reversed() {
            switch lists.verdict(on: ruleId, kind: kind) {
            case .runs: return true
            case .isOff: return false
            case .leavesOpen: continue
            }
        }
        return kind == .standard
    }
}

/// The rule lists of the configs a file pulls in with `parent_config` and `child_config`, and of those they pull
/// in. SwiftLint reads the parents before the file, so the file can override them, and the children after it, so it
/// can't override those.
nonisolated struct LinkedRuleLists: Equatable, Sendable {
    private struct Child: Equatable {
        /// Its path from the workspace, or its URL.
        let name: String
        let lists: RuleLists
    }

    private var parents: [RuleLists] = []
    private var children: [Child] = []

    init() {
        // Of a file that pulls in nothing.
    }

    /// `configs` are the ones pulled in, in the order SwiftLint merges them. It ignores them all, and the
    /// file too, when it can't use one of them, so then they say nothing.
    @MainActor
    init(_ configs: [DiscoveredConfig]) {
        guard !configs.contains(where: { $0.failsInSwiftLint || $0.config?.hasOnlyRulesConflict == true }) else {
            return
        }
        for linked in configs {
            guard let config = linked.config, let position = linked.rootGraphPosition else { continue }
            let lists = RuleLists(config)
            if position < 0 {
                parents.append(lists)
            } else {
                children.append(Child(name: linked.relativePath, lists: lists))
            }
        }
    }

    /// The lists SwiftLint goes by, for a file with the lists `own`.
    func around(_ own: RuleLists) -> RuleListSequence {
        RuleListSequence(parents + [own] + children.map(\.lists))
    }

    /// The same without the children: what the file can change.
    func before(_ own: RuleLists) -> RuleListSequence {
        RuleListSequence(parents + [own])
    }

    /// What `custom_rules` stands for in the `only_rules` of a file with the lists `own`: its custom rules, and those
    /// of the configs read after it. `nameable` are the ones the list can name instead. SwiftLint checks the names
    /// as it merges the next config, and drops, with a warning, that of a rule only a later one defines.
    func customRulesStoodFor(in own: RuleLists) -> (all: Set<String>, nameable: Set<String>) {
        let after = [own] + children.map(\.lists)
        let usable = after.reduce(into: Set()) { $0.formUnion($1.customRules) }
        let known = (parents + after.prefix(2)).reduce(into: Set()) { $0.formUnion($1.customRules) }
        let all = after.reduce(into: usable) { $0.formUnion($1.rejectedCustomRules) }
        return (all, usable.intersection(known))
    }

    /// Whether SwiftLint uses no other config with the file.
    var isEmpty: Bool { parents.isEmpty && children.isEmpty }

    /// The name of the config read after the file, with the lists `own`, that leaves no custom rule running, or
    /// one, against `enabled`.
    func childDecidingCustomRules(after own: RuleLists, from enabled: Bool) -> String? {
        func run(before count: Int) -> Bool {
            RuleListSequence(parents + [own] + children.prefix(count).map(\.lists))
                .run(RuleLists.customRulesId, kind: .standard)
        }
        guard run(before: children.count) != enabled else { return nil }
        return children.indices.last { run(before: $0) == enabled }.map { children[$0].name }
    }

    /// The name of the config read after the file that turns `ruleId` on, or off, against `enabled`.
    func child(keeping ruleId: String, kind: RuleListKind, from enabled: Bool) -> String? {
        for child in children.reversed() {
            switch child.lists.verdict(on: ruleId, kind: kind) {
            case .runs: return enabled ? nil : child.name
            case .isOff: return enabled ? child.name : nil
            case .leavesOpen: continue
            }
        }
        return nil
    }
}

extension YAMLConfigurationEngine.YAMLConfig {
    /// The rule lists SwiftLint goes by: this file's, among those of the configs it pulls in.
    var ruleListSequence: RuleListSequence {
        linkedRules.around(RuleLists(self))
    }

    /// This configuration, read again from text, with what `other` knows of the configs the file pulls in.
    func knowingLinks(of other: Self) -> Self {
        var knowing = self
        knowing.linkedCustomRuleIds = other.linkedCustomRuleIds
        knowing.linkedRules = other.linkedRules
        knowing.linkedSettings = other.linkedSettings
        return knowing
    }

    /// Throws if a config this file pulls in with `child_config` leaves one of `rules` on, or off, against
    /// `enabled`. SwiftLint reads that config last, so no change to this file can help.
    public func checkLinkedConfigs(allow rules: [Rule], enabled: Bool) throws {
        var decided: [String: [String]] = [:]
        for rule in rules {
            if let child = child(keeping: rule.id, kind: RuleListKind(rule), from: enabled) {
                decided[child, default: []].append(rule.id)
            }
        }
        guard decided.isEmpty else {
            throw YAMLConfigError.decidedByChildConfigs(decided, enabled: enabled)
        }
    }

    /// Those of `rules` that a config this file pulls in with `child_config` turns on, or off, against `enabled`.
    public func overruledByLinkedConfigs(_ rules: [Rule], enabled: Bool) -> [Rule] {
        rules.filter { child(keeping: $0.id, kind: RuleListKind($0), from: enabled) != nil }
    }

    /// The name of the `child_config` that turns the rule on, or off, against `enabled`. Beneath an `only_rules`,
    /// what one does to `custom_rules` depends on the custom rules this file has turned on or off by then.
    func child(keeping ruleId: String, kind: RuleListKind, from enabled: Bool) -> String? {
        if ruleId == RuleLists.customRulesId, ruleListSequence.isBeneathOnlyRules {
            var changed = self
            if enabled {
                changed.enableRule(ruleId, kind: .standard)
                return linkedRules.childDecidingCustomRules(after: RuleLists(changed), from: enabled)
            }
            if (try? changed.disableRule(ruleId, kind: .standard)) != nil {
                return linkedRules.childDecidingCustomRules(after: RuleLists(changed), from: enabled)
            }
        }
        return linkedRules.child(keeping: ruleId, kind: kind, from: enabled)
    }
}
