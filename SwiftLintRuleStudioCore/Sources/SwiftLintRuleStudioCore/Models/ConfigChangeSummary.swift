//
//  ConfigChangeSummary.swift
//  SwiftLintRuleStudio
//
//  What changed between two configurations, in terms of what SwiftLint does.
//

import Yams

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
        public let details: [String]

        public var id: String { ruleId }

        public init(ruleId: String, details: [String]) {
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
    public let pathChanges: [String]
    /// Everything else that changes what SwiftLint does: `only_rules`, `all`, the reporter,
    /// and settings the app doesn't model, such as `custom_rules` or `warning_threshold`.
    public let otherChanges: [String]

    /// True when nothing that affects SwiftLint changes — though the text may still differ.
    public var isEmpty: Bool {
        turnedOn.isEmpty && turnedOff.isEmpty && settingsChanged.isEmpty
            && pathChanges.isEmpty && otherChanges.isEmpty
    }

    public init(
        turnedOn: [String] = [],
        turnedOff: [String] = [],
        settingsChanged: [SettingChange] = [],
        pathChanges: [String] = [],
        otherChanges: [String] = []
    ) {
        self.turnedOn = turnedOn
        self.turnedOff = turnedOff
        self.settingsChanged = settingsChanged
        self.pathChanges = pathChanges
        self.otherChanges = otherChanges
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
            // The rules it stands for are listed by name, or as a change to `custom_rules`.
            named.remove(YAMLConfigurationEngine.YAMLConfig.customRulesKey)
        }
        // The rules SwiftLint doesn't have: those the project defines, here or in a linked config, and
        // those of another version. None runs by default. Without the catalog only the former are known.
        let customRules = before.customRuleIdsInReach.union(after.customRuleIdsInReach).subtracting(known)
        let foreignRules = known.isEmpty ? customRules : named.subtracting(known)
        let readBefore = before.asSwiftLintReadsIt
        let readAfter = after.asSwiftLintReadsIt
        let old = RuleSwitches(readBefore)
        let new = RuleSwitches(readAfter)
        func wasOn(_ ruleId: String) -> Bool {
            if before.hasOnlyRulesConflict, foreignRules.contains(ruleId) { return false }
            return old.isOn(ruleId, kind: kindOf(ruleId))
        }
        func isOn(_ ruleId: String) -> Bool {
            if after.hasOnlyRulesConflict, foreignRules.contains(ruleId) { return false }
            return new.isOn(ruleId, kind: kindOf(ruleId))
        }

        // A rule neither configuration names can still change, through `only_rules` or `all`.
        let ruleIds = named.sorted()
        let rulesTurnedOn = ruleIds.filter { !wasOn($0) && isOn($0) }
        let rulesTurnedOff = ruleIds.filter { wasOn($0) && !isOn($0) }

        // A rule switched on or off isn't also reported as reconfigured.
        let reconfigurable = Set(old.rules.keys).union(new.rules.keys)
            .subtracting(rulesTurnedOn)
            .subtracting(rulesTurnedOff)
        let changedSettings = reconfigurable.sorted().compactMap { ruleId -> SettingChange? in
            let details = Self.settingDetails(before: old.rules[ruleId], after: new.rules[ruleId])
            return details.isEmpty ? nil : SettingChange(ruleId: ruleId, details: details)
        }

        self.init(
            turnedOn: rulesTurnedOn,
            turnedOff: rulesTurnedOff,
            settingsChanged: changedSettings,
            pathChanges: Self.excludedChanges(readBefore.excluded, readAfter.excluded)
                + Self.includedChanges(readBefore.included, readAfter.included),
            otherChanges: Self.ruleListNotes(
                old: old,
                new: new,
                ignored: (before: before.hasOnlyRulesConflict, after: after.hasOnlyRulesConflict),
                isSameFile: before == after,
                labels: labels
            ) + Self.otherSettingChanges(before: readBefore, after: readAfter)
        )
    }

    /// The kind of each rule: the catalog's, or else the one the lists that name it are for.
    private static func ruleKinds(
        _ before: YAMLConfigurationEngine.YAMLConfig,
        _ after: YAMLConfigurationEngine.YAMLConfig,
        knownRules: [Rule]
    ) -> (String) -> RuleListKind {
        let old = RuleSwitches(before)
        let new = RuleSwitches(after)
        let catalog = Dictionary(knownRules.map { ($0.id, RuleListKind($0)) }) { first, _ in first }
        return { ruleId in
            if let known = catalog[ruleId] { return known }
            if old.analyzer.contains(ruleId) || new.analyzer.contains(ruleId) { return .analyzer }
            if old.optIn.contains(ruleId) || new.optIn.contains(ruleId) { return .optIn }
            return .standard
        }
    }

    // MARK: - Settings

    private static func settingDetails(before: RuleConfiguration?, after: RuleConfiguration?) -> [String] {
        var details: [String] = []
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

    private static func excludedChanges(_ before: [String]?, _ after: [String]?) -> [String] {
        let old = before ?? []
        let new = after ?? []
        let added = new.filter { !old.contains($0) }
        let removed = old.filter { !new.contains($0) }
        return (added.isEmpty ? [] : ["Now excluded: \(listed(added))"])
            + (removed.isEmpty ? [] : ["No longer excluded: \(listed(removed))"])
    }

    /// `included` limits linting to its paths; without it — or with an empty list — every
    /// path is linted. So adding or removing the list changes far more than the paths it names.
    private static func includedChanges(_ before: [String]?, _ after: [String]?) -> [String] {
        let old = before ?? []
        let new = after ?? []
        switch (old.isEmpty, new.isEmpty) {
        case (true, true):
            return []

        case (true, false):
            return ["Only these paths are linted now: \(listed(new))"]

        case (false, true):
            return ["included removed: every path is linted again"]

        case (false, false):
            let added = new.filter { !old.contains($0) }
            let removed = old.filter { !new.contains($0) }
            return (added.isEmpty ? [] : ["Now included: \(listed(added))"])
                + (removed.isEmpty ? [] : ["No longer included: \(listed(removed))"])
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
    ) -> [String] {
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
            let note = "SwiftLint ignored the file before, since only_rules clashed with another list, "
                + "and ran its default rules"
            // One line, since the import preview counts them.
            guard let rules = new.onlyRulesText else { return [note] + ruleModeChanges(old: old, new: new) }
            return ["\(note). Now it runs only \(rules)"]
        }
    }

    private static func ignoredNote(_ label: String) -> String {
        "SwiftLint ignores the file of \(label), since only_rules clashes with another list, "
            + "and runs its default rules"
    }

    private static func ruleModeChanges(old: RuleSwitches, new: RuleSwitches) -> [String] {
        var lines: [String] = []
        switch (old.only, new.only) {
        case let (nil, only?):
            let count = only.count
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

    private static func otherSettingChanges(
        before: YAMLConfigurationEngine.YAMLConfig,
        after: YAMLConfigurationEngine.YAMLConfig
    ) -> [String] {
        var lines: [String] = []
        if before.reporter != after.reporter {
            lines.append("reporter: \(before.reporter ?? "default") → \(after.reporter ?? "default")")
        }
        // `enabled_rules` is read as `opt_in_rules` above, and a rule's `[warning, error]` list or
        // bare severity as its settings, so their changes are already counted.
        let keys = Set(before.passthroughNodes.keys).union(after.passthroughNodes.keys)
            .subtracting(["enabled_rules"])
            .subtracting(before.shorthandRules.keys)
            .subtracting(after.shorthandRules.keys)
        for key in keys.sorted() {
            switch (before.passthroughNodes[key], after.passthroughNodes[key]) {
            case let (old?, new?) where !sameValue(old, new):
                if let oldScalar = old.scalar?.string, let newScalar = new.scalar?.string {
                    lines.append("\(key): \(oldScalar) → \(newScalar)")
                } else {
                    lines.append("\(key) changed")
                }

            case (nil, _?):
                lines.append("\(key) added")

            case (_?, nil):
                lines.append("\(key) removed")

            default:
                break
            }
        }
        return lines
    }

    /// Whether two settings the engine doesn't model hold the same value, whatever order their
    /// keys are written in. Comparing the nodes themselves counts key order.
    private static func sameValue(_ lhs: Node, _ rhs: Node) -> Bool {
        guard let left = try? YAMLConfigurationEngine.nodeToAny(lhs),
              let right = try? YAMLConfigurationEngine.nodeToAny(rhs) else { return lhs == rhs }
        return LayoutPreservingEdit.sameValue(left, right)
    }
}

public extension YAMLConfigurationEngine.ConfigDiff {
    /// This diff with its change summary worked out again using the rule catalog, which says
    /// for certain which rules are opt-in. Unchanged when the diff carries no summary, the
    /// catalog is empty, or either side doesn't parse.
    func knowing(_ rules: [Rule]) -> Self {
        guard changes != nil, !rules.isEmpty,
              let old = try? YAMLConfigurationEngine.parse(before).knowingLinks(of: links.before),
              let new = try? YAMLConfigurationEngine.parse(after).knowingLinks(of: links.after) else { return self }
        var knowing = Self(
            addedRules: addedRules,
            removedRules: removedRules,
            modifiedRules: modifiedRules,
            before: before,
            after: after,
            changes: ConfigChangeSummary(from: old, to: new, knownRules: rules)
        )
        knowing.links = links
        return knowing
    }
}
