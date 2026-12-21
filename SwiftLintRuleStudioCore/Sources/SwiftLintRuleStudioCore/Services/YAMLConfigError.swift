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
    case invalidPath(path: String)
    case fileNotFound
    case writeFailed(String)
    /// `only_rules` alongside `opt_in_rules` or `disabled_rules`, which SwiftLint rejects.
    case onlyRulesConflict
    /// Turning these rules off would empty `only_rules`, which SwiftLint reads as no list.
    case wouldEmptyOnlyRules(ruleIds: [String])

    public var errorDescription: String? {
        switch self {
        case .parseError(let message):
            return "Failed to parse YAML: \(message)"

        case .serializationError(let message):
            return "Failed to serialize YAML: \(message)"

        case let .invalidSeverity(ruleId, severity):
            return "Invalid severity '\(severity)' for rule '\(ruleId)'. Must be 'warning' or 'error'."

        case .invalidPath(let path):
            return "Invalid path: \(path)"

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
        }
    }
}
