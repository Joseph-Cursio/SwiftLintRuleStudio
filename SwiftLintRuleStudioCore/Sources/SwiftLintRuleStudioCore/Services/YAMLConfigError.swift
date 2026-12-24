//
//  YAMLConfigError.swift
//  SwiftLintRuleStudio
//
//  Why a configuration can't be read, changed or saved.
//

import Foundation

public enum YAMLConfigError: LocalizedError, Sendable {
    case parseError(String)
    case serializationError(String)
    case invalidSeverity(ruleId: String, severity: String)
    case fileNotFound
    case writeFailed(String)
    /// `only_rules` alongside `opt_in_rules` or `disabled_rules`, which SwiftLint rejects.
    case onlyRulesConflict
    /// Turning these rules off would empty `only_rules`, which SwiftLint reads as no list.
    case wouldEmptyOnlyRules(ruleIds: [String])
    /// The configs that turn rules on, or off, against `enabled`, each with those rules. They are pulled in
    /// with `child_config`, so SwiftLint reads them last, and the file can't change that.
    case decidedByChildConfigs([String: [String]], enabled: Bool)
    /// The configs that have the settings of rules, each with those rules. They are pulled in with `child_config` too.
    case settingsDecidedByChildConfigs([String: [String]])

    public var errorDescription: String? {
        switch self {
        case .parseError(let message):
            return "Failed to parse YAML: \(message)"

        case .serializationError(let message):
            return "Failed to serialize YAML: \(message)"

        case let .invalidSeverity(ruleId, severity):
            return "Invalid severity '\(severity)' for rule '\(ruleId)'. Must be 'warning' or 'error'."

        case .fileNotFound:
            return "Configuration file not found"

        case .writeFailed(let message):
            return "Failed to write configuration: \(message)"

        case .onlyRulesConflict:
            return "SwiftLint can't use a configuration that lists rules under only_rules and also under "
                + "opt_in_rules or disabled_rules. It ignores the whole file and falls back to its default "
                + "configuration, so the change wasn't saved."

        case .wouldEmptyOnlyRules(let ruleIds):
            let names = ruleIds.joined(separator: ", ")
            return "Turning off \(names) would leave only_rules empty. SwiftLint treats an empty only_rules "
                + "as no list at all and runs its default rules, so this would turn on every default rule "
                + "instead. Turn on another rule first."

        case let .decidedByChildConfigs(decided, enabled):
            return Self.childConfigsDecide(decided, enabled: enabled)

        case .settingsDecidedByChildConfigs(let decided):
            return Self.childConfigsHaveSettings(decided)
        }
    }

    private static func childConfigsHaveSettings(_ decided: [String: [String]]) -> String {
        let configs = decided.keys.sorted()
        let holders = configs.map { "\($0) has the settings of \((decided[$0] ?? []).joined(separator: ", "))." }
        let them = configs.count == 1 ? "it" : "them"
        return holders.joined(separator: " ")
            + " The configuration pulls \(them) in with child_config, so SwiftLint reads \(them) last, and "
            + "settings saved here would do nothing. Change \(configs.joined(separator: " and ")) instead."
    }

    private static func childConfigsDecide(_ decided: [String: [String]], enabled: Bool) -> String {
        let configs = decided.keys.sorted()
        let decisions = configs.map { config in
            let ruleIds = decided[config] ?? []
            return "\(config) decides whether \(ruleIds.joined(separator: ", ")) "
                + "\(ruleIds.count == 1 ? "runs" : "run")."
        }
        let isOneRule = decided.values.joined().count == 1
        let them = configs.count == 1 ? "it" : "them"
        return decisions.joined(separator: " ")
            + " The configuration pulls \(them) in with child_config, so SwiftLint reads \(them) last, and "
            + "a change here can't turn \(isOneRule ? "the rule" : "the rules") \(enabled ? "on" : "off"). "
            + "Change \(configs.joined(separator: " and ")) instead."
    }
}
