//
//  BulkRuleChange.swift
//  SwiftLintRuleStudio
//
//  A change made to several rules from the rule list
//

import Foundation
import SwiftLintRuleStudioCore

/// Every rule selected is one the change leaves out.
private struct NothingToChangeError: LocalizedError {
    let errorDescription: String?
}

/// What the user asked for, not the configuration it led to: the file can be edited in another app while the
/// preview is up, so saving makes the change again, to the file as it is then.
struct BulkRuleChange {
    enum Action {
        case turnOn, turnOff
        case setSeverity(Severity)
    }

    let action: Action
    let ruleIds: Set<String>

    /// Makes the change to `config`, unless SwiftLint would reject the result. `rules` are those SwiftLint has.
    /// - Returns: What the change leaves out, for its preview to say. `nil` when it covers every rule.
    func apply(to config: inout YAMLConfigurationEngine.YAMLConfig, rules: [Rule]) throws -> String? {
        switch action {
        case .turnOn:
            let kind = Self.listKind(in: rules)
            return try change(&config, to: true, rules: rules) { config, ruleIds in
                for ruleId in ruleIds {
                    // only_rules when the file has one, otherwise opt_in_rules / analyzer_rules.
                    // This used to ignore only_rules: an opt-in rule went into opt_in_rules beside
                    // it, which SwiftLint rejects (issue #83), and a default rule went nowhere.
                    config.turnOnRule(ruleId, kind: kind(ruleId))
                }
            }

        case .turnOff:
            // The whole selection at once: under only_rules, turning off every listed rule
            // would empty the list, which SwiftLint reads as "run the default rules". Rule by
            // rule, that would trip partway through and leave the earlier ones half-done.
            return try change(&config, to: false, rules: rules) { config, ruleIds in
                try config.turnOffRules(ruleIds, kind: Self.listKind(in: rules))
            }

        case .setSeverity(let severity):
            return try setSeverity(severity, in: &config, rules: rules)
        }
    }

    /// Turns the rules on or off by `change`. Those a `child_config` decides, which no change to this file can
    /// turn on or off, are left out, and what is returned says why.
    private func change(
        _ config: inout YAMLConfigurationEngine.YAMLConfig,
        to enabled: Bool,
        rules: [Rule],
        by change: (inout YAMLConfigurationEngine.YAMLConfig, [String]) throws -> Void
    ) throws -> String? {
        let selected = rules.filter { ruleIds.contains($0.id) }
        let overruled = Set(config.overruledByLinkedConfigs(selected, enabled: enabled).map(\.id))
        var note: String?
        do {
            try config.checkLinkedConfigs(allow: selected, enabled: enabled)
        } catch where overruled.count < ruleIds.count {
            note = error.localizedDescription
        }
        try change(&config, ruleIds.subtracting(overruled).sorted())
        // Asked of the result, not of the file as it is, since the change itself can empty the list
        // that clashes. Rule Detail and Rule Audit save such a change too.
        try Self.checkCanSave(config)
        return note
    }

    /// Rules that are off are left out, and so are those whose settings a `child_config` has. What is returned says
    /// why.
    private func setSeverity(
        _ severity: Severity, in config: inout YAMLConfigurationEngine.YAMLConfig, rules: [Rule]
    ) throws -> String? {
        // A severity changes no list, so it can't settle a clash.
        try Self.checkCanSave(config)
        let selected = rules.filter { ruleIds.contains($0.id) }.sorted { $0.id < $1.id }
        let skipped = config.setSeverity(severity, of: selected).map(\.id)
        guard skipped.isEmpty || skipped.count < selected.count else {
            throw NothingToChangeError(errorDescription: SkippedRulesMessage.allSkipped(skipped))
        }
        var notes = skipped.isEmpty ? [] : [SkippedRulesMessage.someSkipped(skipped)]
        let thatAreOn = selected.filter { !skipped.contains($0.id) }
        do {
            try config.checkLinkedSettings(allow: severity, of: thatAreOn)
        } catch {
            notes.append(error.localizedDescription)
            if config.overruledByLinkedConfigs(thatAreOn, severity: severity).count == thatAreOn.count {
                throw NothingToChangeError(errorDescription: notes.joined(separator: "\n\n"))
            }
        }
        return notes.isEmpty ? nil : notes.joined(separator: "\n\n")
    }

    /// SwiftLint rejects a file with `only_rules` beside `opt_in_rules` or `disabled_rules`, and
    /// saving one is refused. Checked before the preview rather than after the user has approved it.
    private static func checkCanSave(_ config: YAMLConfigurationEngine.YAMLConfig) throws {
        if config.hasOnlyRulesConflict { throw YAMLConfigError.onlyRulesConflict }
    }

    /// Which list turns a rule on. A rule missing from `rules` is treated as a
    /// default rule, so disabling it still takes effect.
    private static func listKind(in rules: [Rule]) -> (String) -> RuleListKind {
        { ruleId in rules.first { $0.id == ruleId }.map(RuleListKind.init) ?? .standard }
    }
}
