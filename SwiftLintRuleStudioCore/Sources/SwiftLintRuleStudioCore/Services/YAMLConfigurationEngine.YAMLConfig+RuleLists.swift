//
//  YAMLConfigurationEngine.YAMLConfig+RuleLists.swift
//  SwiftLintRuleStudio
//

/// How the rule lists combine, mirroring `Configuration.RulesMode.init` in SwiftLint:
///
/// - A non-empty `only_rules` puts the file in only mode. SwiftLint then runs
///   `only_rules ∪ analyzer_rules` and nothing else. An empty `only_rules` counts as no
///   list at all.
/// - In only mode a non-empty `opt_in_rules` or `disabled_rules` is an error. SwiftLint
///   ignores the whole file — `included`, `excluded` and every rule setting with it — and
///   falls back to its default configuration (a nested config aborts the run instead).
///   This is issue #83: the app used to write exactly that.
/// - An id listed under both `only_rules` and `analyzer_rules` runs once but prints
///   "listed multiple times".
/// - Every list is read through ``SwiftLintDeprecations/currentName(of:)``: a deprecated
///   alias such as `variable_name` names its rule (`identifier_name`) in any list. SwiftLint
///   checks for duplicates before mapping aliases, so an alias beside its rule's current name
///   prints no warning.
public extension YAMLConfigurationEngine.YAMLConfig {

    /// Whether SwiftLint runs this file in only mode.
    var usesOnlyRules: Bool {
        !(onlyRules ?? []).isEmpty
    }

    /// Whether SwiftLint rejects this file: `only_rules` together with a non-empty
    /// `opt_in_rules` or `disabled_rules`. (The parser reads the deprecated `enabled_rules`
    /// into ``optInRules``, as SwiftLint does, so it counts too.)
    var hasOnlyRulesConflict: Bool {
        usesOnlyRules && (!(optInRules ?? []).isEmpty || !(disabledRules ?? []).isEmpty)
    }

    /// Ids listed under both `only_rules` and `analyzer_rules`, in `only_rules` order.
    var rulesInOnlyAndAnalyzerRules: [String] {
        guard usesOnlyRules, let analyzerRules else { return [] }
        let analyzerIds = Set(analyzerRules)
        return Self.deduplicated((onlyRules ?? []).filter(analyzerIds.contains))
    }

    // MARK: - Turning rules on and off

    /// Turns `ruleId` on in the rule lists, in whichever mode the file is in.
    ///
    /// Touches the four lists only; the per-rule settings in ``rules`` stay the caller's.
    /// Starting from a file SwiftLint accepts, the result is one it accepts too:
    ///
    /// - In only mode the rule goes into `only_rules` — never `opt_in_rules`, which would
    ///   make SwiftLint reject the file. An analyzer rule goes into `analyzer_rules` instead,
    ///   which SwiftLint unions with `only_rules`. A rule already in either list is left
    ///   where it is rather than listed twice.
    /// - Otherwise an opt-in rule goes into `opt_in_rules` and an analyzer rule into
    ///   `analyzer_rules`, unless `all` there or an entry in the other list has it on. A standard
    ///   rule needs no list.
    /// - Either way it leaves `disabled_rules`.
    ///
    /// Outside only mode the file also overrides its `parent_config`. A standard rule that one turns off, or
    /// leaves out of its `only_rules`, goes into `opt_in_rules`, which SwiftLint takes for a rule of any kind
    /// there. An opt-in or analyzer rule the parent turns on needs no entry.
    ///
    /// A rule is matched under its deprecated aliases too: `disabled_rules: [if_let_shadowing]`
    /// loses that entry when `shorthand_optional_binding` is turned on, and a list already
    /// naming the rule by an alias counts as listing it.
    ///
    /// Turning on `custom_rules` turns on the custom rules, which beneath an `only_rules` can take each one's
    /// name as well: see ``CustomRuleMerge``.
    mutating func enableRule(_ ruleId: String, kind: RuleListKind) {
        guard ruleId != Self.customRulesKey || !listsBeforeChildren.isBeneathOnlyRules else {
            enableCustomRules()
            return
        }
        Self.remove(ruleId, from: &disabledRules)
        // Listing a rule twice prints "listed multiple times".
        guard !listsBeforeChildren.run(ruleId, kind: kind) else { return }
        list(ruleId, kind: kind)
    }

    /// Turns on `custom_rules` beneath an `only_rules`, by the names of the custom rules.
    ///
    /// First it takes back what turning it off wrote, so the custom rules that ran before run again. If none does,
    /// it lists them all, apart from those `disabled_rules` names here or in a config before this one. If that
    /// starts none either, it lists those too.
    private mutating func enableCustomRules() {
        guard usesOnlyRules || !startsCustomRules else { return }
        let customRules = listsBeforeChildren.customRules
        if let disabled = disabledRules, let start = disabled.firstIndex(of: Self.customRulesKey) {
            // Turning it off lists the names after `custom_rules`, so one before it is the user's.
            // SwiftLint may have come to reject one of them since.
            let defined = customRules.union(listsBeforeChildren.rejectedCustomRules)
            let written = defined.intersection(disabled[start...]).subtracting(disabled[..<start])
            for ruleId in written.union([Self.customRulesKey]) {
                Self.remove(ruleId, from: &disabledRules)
            }
        }
        guard !startsCustomRules else { return }

        if !listsBeforeChildren.turnOn(Self.customRulesKey, kind: .standard) {
            list(Self.customRulesKey, kind: .standard)
        }
        let disabled = listsBeforeChildren.effective.reduce(into: Set()) { $0.formUnion($1.disabled) }
        listCustomRules(customRules.subtracting(disabled))
        if !startsCustomRules { listCustomRules(customRules) }
    }

    /// Whether a custom rule runs, by this file and all it pulls in.
    private var startsCustomRules: Bool {
        ruleListSequence.run(Self.customRulesKey, kind: .standard)
    }

    private mutating func listCustomRules(_ ruleIds: Set<String>) {
        for ruleId in ruleIds.sorted() {
            Self.remove(ruleId, from: &disabledRules)
            if !listsBeforeChildren.customRulesThatRun.contains(ruleId) {
                list(ruleId, kind: .standard)
            }
        }
    }

    /// Adds `ruleId` to the list that turns on a rule of its kind.
    private mutating func list(_ ruleId: String, kind: RuleListKind) {
        if kind == .analyzer {
            Self.append(ruleId, to: &analyzerRules)
        } else if usesOnlyRules {
            Self.append(ruleId, to: &onlyRules)
        } else {
            Self.append(ruleId, to: &optInRules)
        }
    }

    /// The lists of this file and of the configs SwiftLint reads before it.
    private var listsBeforeChildren: RuleListSequence {
        linkedRules.before(RuleLists(self))
    }

    /// Turns `ruleId` off in the rule lists. See ``disableRules(_:kind:)``.
    mutating func disableRule(_ ruleId: String, kind: RuleListKind) throws {
        try disableRules([ruleId]) { _ in kind }
    }

    /// Turns `ruleIds` off in the rule lists, in whichever mode the file is in.
    ///
    /// - In only mode each rule leaves `only_rules` and `analyzer_rules`, and nothing is
    ///   added to `disabled_rules`, which SwiftLint would reject.
    /// - Otherwise an opt-in or analyzer rule leaves its list, and a standard rule goes into
    ///   `disabled_rules`, as does a rule that `all` still turns on. A `parent_config` can change which of
    ///   the two it takes: a rule of any kind that one turns on goes into `disabled_rules`, and one it turns
    ///   off needs no entry.
    ///
    /// The batch is checked as a whole before anything changes: it throws
    /// ``YAMLConfigError/wouldEmptyOnlyRules(ruleIds:)`` rather than empty `only_rules`.
    /// An empty `only_rules` is SwiftLint's default mode, so emptying the list would turn
    /// on every default rule — the opposite of turning the last ones off. Taking the rules
    /// one at a time would hit that partway through and leave the earlier ones on. In a file SwiftLint
    /// ignores it throws ``YAMLConfigError/onlyRulesConflict`` instead: the repair can add rules to
    /// `only_rules`, and has to come first anyway.
    ///
    /// Like ``enableRule(_:kind:)``, a rule's deprecated aliases count as the rule: each one
    /// leaves the lists with it, and a rule `disabled_rules` already names by an alias isn't
    /// added a second time.
    ///
    /// Beneath an `only_rules`, turning off `custom_rules` takes each custom rule the same way, by its name. In
    /// `disabled_rules` the names follow `custom_rules`, by which turning it on again knows them. One whose settings
    /// SwiftLint rejects leaves the lists as well, or it would start once they are put right.
    mutating func disableRules(_ ruleIds: [String], kind: (String) -> RuleListKind) throws {
        let takesCustomRules = ruleIds.contains(Self.customRulesKey) && listsBeforeChildren.isBeneathOnlyRules
        let customRules = takesCustomRules
            ? listsBeforeChildren.customRules.union(listsBeforeChildren.rejectedCustomRules)
            : []
        if usesOnlyRules {
            let removing = customRules.union(ruleIds.map(SwiftLintDeprecations.currentName(of:)))
            let only = onlyRules ?? []
            if only.map(SwiftLintDeprecations.currentName(of:)).allSatisfy(removing.contains) {
                throw hasOnlyRulesConflict
                    ? YAMLConfigError.onlyRulesConflict
                    : YAMLConfigError.wouldEmptyOnlyRules(ruleIds: only)
            }
        }
        for ruleId in customRules {
            removeFromListsThatTurnOn(ruleId)
        }
        for ruleId in ruleIds {
            removeFromListsThatTurnOn(ruleId)
            if !usesOnlyRules, listsBeforeChildren.turnOn(ruleId, kind: kind(ruleId)) {
                Self.append(ruleId, to: &disabledRules)
            }
        }
        let running = listsBeforeChildren.customRulesThatRun
        guard takesCustomRules, !usesOnlyRules, !running.isEmpty else { return }
        for ruleId in [Self.customRulesKey] + running.sorted() {
            Self.append(ruleId, to: &disabledRules)
        }
    }

    private mutating func removeFromListsThatTurnOn(_ ruleId: String) {
        Self.remove(ruleId, from: &onlyRules)
        Self.remove(ruleId, from: &analyzerRules)
        Self.remove(ruleId, from: &optInRules)
    }

    // MARK: - Repair

    /// This configuration with its rule lists rewritten so SwiftLint accepts them.
    ///
    /// Changes nothing unless the file is in only mode. Then:
    ///
    /// 1. A conflict is folded into `only_rules`, the way SwiftLint itself combines a parent's
    ///    `only_rules` with a child config's lists: `only_rules ∪ opt_in_rules − disabled_rules`.
    ///    That also recovers what was meant in every file the app used to break — rules the
    ///    Rule Browser turned on landed only in `opt_in_rules`, and rules it turned off stayed
    ///    in `only_rules` and went into `disabled_rules`. `opt_in_rules` and `disabled_rules`
    ///    are then dropped, and their comment blocks move above
    ///    `only_rules`. `all` is not carried over: it names every opt-in rule only in default
    ///    mode. If every listed rule is also disabled, the fold would empty `only_rules` and
    ///    turn on every default rule, so `only_rules` is kept as it was instead. Either way, a
    ///    disabled rule leaves `analyzer_rules`.
    ///
    ///    `custom_rules` in a list stands for the custom rules of this file and of the configs read after it. If
    ///    `disabled_rules` names one of those, the names of the others replace it (issue #191), apart from any
    ///    SwiftLint would reject. They go at the end, where a save can add them without writing the list out again,
    ///    which would lose its comments. If `disabled_rules` has `custom_rules` itself, every custom rule leaves the
    ///    lists, even one listed by name, as SwiftLint has it in a file without `only_rules`. If that would empty
    ///    `only_rules`, those it lists by name stay, unless `disabled_rules` names them too (issue #361). If it lists
    ///    none, those `opt_in_rules` lists by name take their place.
    ///
    ///    A custom rule with the name of one of SwiftLint's own rules takes that rule out with it, since nothing here
    ///    knows SwiftLint's rules. SwiftLint would leave its own on in a file without `only_rules`.
    /// 2. An id listed under both `only_rules` and `analyzer_rules` keeps only its
    ///    `analyzer_rules` entry — unless that would empty `only_rules`, in which case it keeps
    ///    the `only_rules` one. SwiftLint runs the union, so neither changes what runs.
    ///
    /// Idempotent, never leaves a conflict, and never empties a non-empty `only_rules`.
    ///
    /// The fold reads a deprecated alias as its rule, as SwiftLint does: `disabled_rules:
    /// [variable_name]` takes `identifier_name` out of `only_rules`, and an alias in
    /// `opt_in_rules` of a rule `only_rules` already lists isn't added twice. Step 2 compares
    /// ids as written, as SwiftLint's "listed multiple times" warning does.
    func normalizedRuleLists() -> Self {
        guard usesOnlyRules else { return self }
        var result = self
        if hasOnlyRulesConflict {
            result.foldConflictIntoOnlyRules()
        }
        result.removeAnalyzerRulesFromOnlyRules()
        return result
    }

    private mutating func foldConflictIntoOnlyRules() {
        let disabledByName = Set((disabledRules ?? []).map(SwiftLintDeprecations.currentName(of:)))
        var disabled = disabledByName
        if disabled.contains(Self.customRulesKey) {
            let inReach = ruleListSequence
            disabled.formUnion(inReach.customRules.union(inReach.rejectedCustomRules))
        }
        let only = onlyRules ?? []
        let listed = only + (optInRules ?? []).filter { $0 != RuleLists.all }
        // The later ones leave custom rules on that `custom_rules` disables, so the opt-in rules come last.
        for (list, off) in [(listed, disabled), (only, disabledByName), (listed, disabledByName)] {
            let folded = entries(of: list, without: off)
            guard !folded.isEmpty else { continue }
            onlyRules = Self.deduplicatedByRule(folded)
            break
        }
        // A disabled analyzer rule has to leave `analyzer_rules` too, or it keeps running. That list
        // can be emptied, unlike `only_rules`: without it no analyzer rule runs.
        if let analyzers = analyzerRules.map({ entries(of: $0, without: disabled) }) {
            analyzerRules = analyzers.isEmpty ? nil : analyzers
        }

        // A list SwiftLint can't read isn't part of the conflict, so it stays, and its comment with it.
        var blocks = [("opt_in_rules", optInRules), ("disabled_rules", disabledRules)].compactMap { key, list in
            list == nil ? nil : comments[key]
        }
        if !blocks.isEmpty {
            if let own = comments["only_rules"] {
                blocks.insert(own, at: 0)
            }
            comments["only_rules"] = blocks.joined(separator: "\n")
        }
        optInRules = nil
        disabledRules = nil
    }

    /// The entries of `list` that aren't `disabled`. If `custom_rules` is one of them but stands for a rule that is
    /// disabled, the names of the others replace it, at the end.
    private func entries(of list: [String], without disabled: Set<String>) -> [String] {
        let kept = list.filter { !disabled.contains(SwiftLintDeprecations.currentName(of: $0)) }
        guard kept.contains(Self.customRulesKey), let others = customRulesBeside(disabled) else { return kept }
        return kept.filter { $0 != Self.customRulesKey } + others.filter { !kept.contains($0) }
    }

    /// The names to list in place of `custom_rules`, so that it doesn't start one of the `disabled` rules, or nil if
    /// it stands for none of them.
    ///
    /// While SwiftLint can't use one of the linked configs, it uses none, nor this file. Which rules theirs would run
    /// is unknown then, so none of those is named, but one that is disabled still counts: `custom_rules` would start
    /// it once that config is put right. A config the app can't read counts for nothing.
    private func customRulesBeside(_ disabled: Set<String>) -> [String]? {
        let (all, nameable) = linkedRules.customRulesStoodFor(in: RuleLists(self))
        let ofUnusedConfigs = linkedRules.isEmpty ? linkedCustomRuleIds : []
        guard !all.union(ofUnusedConfigs).isDisjoint(with: disabled) else { return nil }
        return nameable.subtracting(disabled).sorted()
    }

    private mutating func removeAnalyzerRulesFromOnlyRules() {
        let duplicated = Set(rulesInOnlyAndAnalyzerRules)
        guard !duplicated.isEmpty else { return }
        let remaining = (onlyRules ?? []).filter { !duplicated.contains($0) }
        if remaining.isEmpty {
            let analyzerOnly = (analyzerRules ?? []).filter { !duplicated.contains($0) }
            analyzerRules = analyzerOnly.isEmpty ? nil : analyzerOnly
        } else {
            onlyRules = remaining
        }
    }

    // MARK: - Helpers

    /// Whether `entry` names the same rule as `ruleId`, under its current name or a deprecated
    /// alias.
    private static func entry(_ entry: String, names ruleId: String) -> Bool {
        SwiftLintDeprecations.currentName(of: entry) == SwiftLintDeprecations.currentName(of: ruleId)
    }

    private static func list(_ list: [String]?, names ruleId: String) -> Bool {
        list?.contains { entry($0, names: ruleId) } == true
    }

    /// Appends `ruleId` unless the list already names the rule, by any name.
    private static func append(_ ruleId: String, to list: inout [String]?) {
        guard !Self.list(list, names: ruleId) else { return }
        list = (list ?? []) + [ruleId]
    }

    /// Removes every entry naming `ruleId`, aliases included, dropping the key when the list
    /// empties — a list is absent or holds something. A list that doesn't name the rule is
    /// left exactly as it was.
    private static func remove(_ ruleId: String, from list: inout [String]?) {
        guard var current = list, Self.list(current, names: ruleId) else { return }
        current.removeAll { entry($0, names: ruleId) }
        list = current.isEmpty ? nil : current
    }

    /// `ids` with each rule kept at its first entry, whatever name later ones use.
    private static func deduplicatedByRule(_ ids: [String]) -> [String] {
        var seen: Set<String> = []
        return ids.filter { seen.insert(SwiftLintDeprecations.currentName(of: $0)).inserted }
    }

    private static func deduplicated(_ ids: [String]) -> [String] {
        var seen: Set<String> = []
        return ids.filter { seen.insert($0).inserted }
    }
}
