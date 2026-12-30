//
//  ConfigChangeSummary.swift
//  SwiftLintRuleStudio
//
//  What changed between two configurations, in terms of what SwiftLint does.
//

/// What changes between two configurations, in terms of what SwiftLint does: which rules
/// start or stop running, which rule settings change, and which paths and other settings
/// change.
///
/// `ConfigDiff`'s added/removed/modified lists compare only the per-rule settings blocks,
/// so turning on an opt-in rule — an `opt_in_rules` entry — registered as no change at all.
/// This reads every list the configuration uses to switch rules on and off, by SwiftLint's
/// precedence, under each rule's current name.
///
/// Whether a rule is on by default comes from `knownRules`, the app's rule catalog. A rule
/// the catalog doesn't know is taken to be opt-in or analyzer if either configuration lists it
/// that way, and on by default otherwise — so without the catalog, taking an opt-in rule out
/// of `disabled_rules` reads as turning it on. Adding or removing `only_rules`, or `all`, also
/// changes rules neither configuration names: with the catalog those are listed too, and either
/// way the change gets a note in ``otherChanges``.
///
/// SwiftLint ignores a file with `only_rules` beside `opt_in_rules` or `disabled_rules`, every
/// setting in it included, and runs its default rules. Such a file is compared as those defaults,
/// so its repair is said to turn off every default rule the file never listed, and to bring in the
/// file's settings, paths and options. A note in ``otherChanges`` says why.
public struct ConfigChangeSummary: Equatable, Sendable {
    /// One rule whose settings change while it stays on, or stays off.
    public struct SettingChange: Equatable, Sendable, Identifiable {
        public let ruleId: String
        /// One line per changed setting, e.g. "warning: 160 → 120".
        public let details: [ChangeLine]

        public var id: String { ruleId }

        public init(ruleId: String, details: [ChangeLine]) {
            self.ruleId = ruleId
            self.details = details
        }
    }

    /// Rules SwiftLint runs afterwards but not before.
    public let turnedOn: [String]
    /// Rules SwiftLint runs before but not afterwards.
    public let turnedOff: [String]
    public let settingsChanged: [SettingChange]
    /// Lines such as "Now excluded: Pods".
    public let pathChanges: [ChangeLine]
    /// Everything else that changes what SwiftLint does: `only_rules`, `all`, the reporter,
    /// and settings the app doesn't model, such as `custom_rules` or `warning_threshold`.
    public let otherChanges: [ChangeLine]
    /// Those of the rules above that are custom rules, not SwiftLint's own.
    public let customRules: Set<String>

    /// True when nothing that affects SwiftLint changes — though the text may still differ.
    public var isEmpty: Bool {
        turnedOn.isEmpty && turnedOff.isEmpty && settingsChanged.isEmpty
            && pathChanges.isEmpty && otherChanges.isEmpty
    }

    public init(
        turnedOn: [String] = [],
        turnedOff: [String] = [],
        settingsChanged: [SettingChange] = [],
        pathChanges: [ChangeLine] = [],
        otherChanges: [ChangeLine] = [],
        customRules: Set<String> = []
    ) {
        self.turnedOn = turnedOn
        self.turnedOff = turnedOff
        self.settingsChanged = settingsChanged
        self.pathChanges = pathChanges
        self.otherChanges = otherChanges
        self.customRules = customRules
    }

    public init(
        from before: YAMLConfigurationEngine.YAMLConfig,
        to after: YAMLConfigurationEngine.YAMLConfig,
        knownRules: [Rule] = []
    ) {
        self.init(from: before, to: after, knownRules: knownRules, labels: nil)
    }

    /// `labels` names the two configurations if they are two projects' files, rather than one file before and
    /// after a change.
    init(
        from before: YAMLConfigurationEngine.YAMLConfig,
        to after: YAMLConfigurationEngine.YAMLConfig,
        knownRules: [Rule],
        labels: (before: String, after: String)?
    ) {
        let kindOf = Self.ruleKinds(before, after, knownRules: knownRules)
        // An ignored file's lists still name rules, and say of which kind they are.
        let known = Set(knownRules.map(\.id))
        var named = before.namedRuleIds.union(after.namedRuleIds).union(known)
        if before.hasOnlyRulesConflict != after.hasOnlyRulesConflict {
            // The catalog has it as a default rule, but it runs nothing for a file that is ignored.
            // The rules it stands for are listed by name.
            named.remove(YAMLConfigurationEngine.YAMLConfig.customRulesKey)
        }
        // The rules SwiftLint doesn't have: those the project defines, here or in a linked config, and
        // those of another version. None runs by default. Without the catalog only the former are known.
        let definedRules = before.customRuleIdsInReach.union(after.customRuleIdsInReach).subtracting(known)
        let foreignRules = known.isEmpty ? definedRules : named.subtracting(known)
        let old = RuleSwitches(before.asSwiftLintReadsIt)
        let new = RuleSwitches(after.asSwiftLintReadsIt)
        func wasOn(_ ruleId: String) -> Bool {
            if before.hasOnlyRulesConflict, foreignRules.contains(ruleId) { return false }
            if definedRules.contains(ruleId) { return old.isCustomRuleOn(ruleId) }
            return old.isOn(ruleId, kind: kindOf(ruleId))
        }
        func isOn(_ ruleId: String) -> Bool {
            if after.hasOnlyRulesConflict, foreignRules.contains(ruleId) { return false }
            if definedRules.contains(ruleId) { return new.isCustomRuleOn(ruleId) }
            return new.isOn(ruleId, kind: kindOf(ruleId))
        }

        let customRulesId = YAMLConfigurationEngine.YAMLConfig.customRulesKey
        if before.hasOnlyRulesConflict != after.hasOnlyRulesConflict || wasOn(customRulesId) == isOn(customRulesId) {
            // No change to `custom_rules` tells of the custom rules that start or stop beside others, or with the file.
            named.formUnion(Self.unmentionedCustomRules(before, after))
        }

        // A rule neither configuration names can still change, through `only_rules` or `all`.
        let ruleIds = named.sorted()
        let rulesTurnedOn = ruleIds.filter { !wasOn($0) && isOn($0) }
        let rulesTurnedOff = ruleIds.filter { wasOn($0) && !isOn($0) }

        // A rule switched on or off isn't also reported as reconfigured.
        let reconfigurable = Set(old.settings.rules.keys).union(new.settings.rules.keys)
            .subtracting(rulesTurnedOn)
            .subtracting(rulesTurnedOff)
        let changedSettings = reconfigurable.sorted().compactMap { ruleId -> SettingChange? in
            let details = Self.settingDetails(before: old.settings.rules[ruleId], after: new.settings.rules[ruleId])
            return details.isEmpty ? nil : SettingChange(ruleId: ruleId, details: details)
        }

        let changedRules = Set(rulesTurnedOn + rulesTurnedOff + changedSettings.map(\.ruleId))
        self.init(
            turnedOn: rulesTurnedOn,
            turnedOff: rulesTurnedOff,
            settingsChanged: changedSettings,
            pathChanges: Self.excludedChanges(old.settings.excluded, new.settings.excluded)
                + Self.includedChanges(old.settings.included, new.settings.included),
            otherChanges: Self.ruleListNotes(
                old: old,
                new: new,
                ignored: (before: before.hasOnlyRulesConflict, after: after.hasOnlyRulesConflict),
                isSameFile: before == after,
                labels: labels
            ) + Self.otherSettingChanges(old.settings, new.settings, switched: rulesTurnedOn + rulesTurnedOff),
            customRules: changedRules.intersection(definedRules)
        )
    }

    // MARK: - Settings

    private static func settingDetails(before: RuleConfiguration?, after: RuleConfiguration?) -> [ChangeLine] {
        var details: [ChangeLine] = []
        if before?.severity != after?.severity {
            let old = before?.severity?.rawValue ?? "default"
            let new = after?.severity?.rawValue ?? "default"
            details.append("severity: \(old) → \(new)")
        }
        let oldParameters = before?.parameters ?? [:]
        let newParameters = after?.parameters ?? [:]
        for key in Set(oldParameters.keys).union(newParameters.keys).sorted() {
            switch (oldParameters[key], newParameters[key]) {
            case let (old?, new?) where old != new:
                details.append("\(key): \(describe(old)) → \(describe(new))")

            case let (nil, new?):
                details.append("\(key): set to \(describe(new))")

            case let (old?, nil):
                details.append("\(key): removed (was \(describe(old)))")

            default:
                break
            }
        }
        return details
    }

    private static func describe(_ value: AnyCodable) -> String {
        value.displayText
    }

    // MARK: - Paths

    /// `paths` in one line, an empty one as `""`: SwiftLint takes it for the config's own folder.
    static func listed(_ paths: [String]) -> String {
        paths.map { $0.isEmpty ? "\"\"" : $0 }.joined(separator: ", ")
    }

    private static func excludedChanges(_ old: [String], _ new: [String]) -> [ChangeLine] {
        let added = ConfiguredPath.entries(new, notIn: old)
        let removed = ConfiguredPath.entries(old, notIn: new)
        return (added.isEmpty ? [] : ["Now excluded: \(paths: added)"])
            + (removed.isEmpty ? [] : ["No longer excluded: \(paths: removed)"])
    }

    /// `included` limits linting to its paths; without it — or with an empty list — every
    /// path is linted. So adding or removing the list changes far more than the paths it names.
    private static func includedChanges(_ old: [String], _ new: [String]) -> [ChangeLine] {
        switch (old.isEmpty, new.isEmpty) {
        case (true, true):
            return []

        case (true, false):
            return ["Only these paths are linted now: \(paths: new)"]

        case (false, true):
            return ["included removed: every path is linted again"]

        case (false, false):
            let added = ConfiguredPath.entries(new, notIn: old)
            let removed = ConfiguredPath.entries(old, notIn: new)
            return (added.isEmpty ? [] : ["Now included: \(paths: added)"])
                + (removed.isEmpty ? [] : ["No longer included: \(paths: removed)"])
        }
    }

    // MARK: - Other settings

    /// What the rule lists change as a whole, and which of the files SwiftLint ignores.
    private static func ruleListNotes(
        old: RuleSwitches,
        new: RuleSwitches,
        ignored: (before: Bool, after: Bool),
        isSameFile: Bool,
        labels: (before: String, after: String)?
    ) -> [ChangeLine] {
        switch ignored {
        case (false, false):
            return ruleModeChanges(old: old, new: new)

        case (true, true):
            // Two projects' files can differ without a difference in what SwiftLint does.
            guard labels != nil, !isSameFile else { return [] }
            return [
                "SwiftLint ignores both files, since only_rules clashes with another list in each, "
                    + "and runs its default rules",
            ]

        case (false, true):
            if let labels { return [ignoredNote(labels.after)] }
            return [
                "SwiftLint ignores the file now, since only_rules clashes with another list, "
                    + "and runs its default rules",
            ]

        case (true, false):
            if let labels { return [ignoredNote(labels.before)] + ruleModeChanges(old: old, new: new) }
            let note: ChangeLine = "SwiftLint ignored the file before, since only_rules clashed with another list, "
                + "and ran its default rules"
            // One line, since the import preview counts them.
            guard let rules = new.onlyRulesText else { return [note] + ruleModeChanges(old: old, new: new) }
            return [note + ". Now it runs only \(rules)"]
        }
    }

    private static func ignoredNote(_ label: String) -> ChangeLine {
        "SwiftLint ignores the file of \(label), since only_rules clashes with another list, "
            + "and runs its default rules"
    }

    private static func ruleModeChanges(old: RuleSwitches, new: RuleSwitches) -> [ChangeLine] {
        var lines: [ChangeLine] = []
        switch (old.only, new.onlyRulesCount) {
        case let (nil, count?):
            lines.append("only_rules added: only the \(count) rule\(count == 1 ? "" : "s") it lists run now")

        case (_?, nil):
            lines.append("only_rules removed: SwiftLint's default rules run again, plus any opt-in rules listed")

        default:
            break
        }
        if old.allOptIn != new.allOptIn {
            lines.append(new.allOptIn
                ? "opt_in_rules: all — every opt-in rule runs now"
                : "opt_in_rules no longer lists all: only the opt-in rules it names run")
        }
        if old.allAnalyzer != new.allAnalyzer {
            lines.append(new.allAnalyzer
                ? "analyzer_rules: all — every analyzer rule runs now"
                : "analyzer_rules no longer lists all: only the analyzer rules it names run")
        }
        return lines
    }
}

public extension YAMLConfigurationEngine.ConfigDiff {
    /// This diff with its change summary worked out again using the rule catalog, which says
    /// for certain which rules are opt-in. Unchanged when the diff carries no summary, the
    /// catalog is empty, or either side doesn't parse.
    func knowing(_ rules: [Rule]) -> Self {
        let texts = summarized ?? (before, after)
        guard changes != nil, !rules.isEmpty,
              let old = try? YAMLConfigurationEngine.parse(texts.before).knowingLinks(of: links.before),
              let new = try? YAMLConfigurationEngine.parse(texts.after).knowingLinks(of: links.after) else {
            return self
        }
        var knowing = Self(
            addedRules: addedRules,
            removedRules: removedRules,
            modifiedRules: modifiedRules,
            before: before,
            after: after,
            changes: ConfigChangeSummary(from: old, to: new, knownRules: rules)
        )
        knowing.links = links
        knowing.summarized = summarized
        return knowing
    }
}
