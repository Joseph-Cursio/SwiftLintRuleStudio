//
//  UnusableNestedConfig.swift
//  SwiftLintRuleStudio
//
//  A nested config SwiftLint stops on.
//

import Foundation
import SwiftLintCLISeam

/// A nested config SwiftLint can't use. It stops when it lints a file this one applies to, and otherwise
/// never reads it: one in a folder that is excluded, or holds no Swift files, does no harm.
///
/// So the mirror holds it as it is, and SwiftLint decides there as it does in the workspace.
nonisolated struct UnusableNestedConfig: Sendable {
    enum Problem: Sendable {
        /// It has `only_rules` beside `opt_in_rules` or `disabled_rules`.
        case onlyRulesConflict
        /// It has settings for this rule under more than one of its names.
        case ruleConfiguredTwice(String)
        case notYAML
        /// It has a list or a mapping for a key.
        case unusableKey
        /// Its lists and mappings are too deep in each other.
        case nestedTooDeep
        case notUTF8

        /// What the error SwiftLint stops with says, or nil when it says it in the user's language.
        var swiftLintError: String? {
            switch self {
            case .onlyRulesConflict: "cannot be used in combination with 'only_rules'"
            case .ruleConfiguredTwice(let rule): "Multiple configurations found for '\(rule)'"
            case .notYAML: "Cannot parse YAML"
            case .unusableKey, .nestedTooDeep: "swiftlint crashed"
            case .notUTF8: nil
            }
        }
    }

    /// The user's file.
    let source: URL
    let contents: Data
    let problem: Problem

    /// Nil when SwiftLint can use the config at `source`; throws when that can't be opened.
    init?(at source: URL) throws {
        contents = try Data(contentsOf: source)
        if let keys = RawConfigKeys.read(source) {
            if let rule = keys.ruleConfiguredTwice {
                problem = .ruleConfiguredTwice(rule)
            } else if keys.hasOnlyRulesConflict {
                problem = .onlyRulesConflict
            } else {
                return nil
            }
        } else {
            problem = Self.problem(of: contents)
        }
        self.source = source
    }

    /// Why ``RawConfigKeys`` couldn't read a config of `contents`.
    private static func problem(of contents: Data) -> Problem {
        guard let text = String(data: contents, encoding: .utf8) else { return .notUTF8 }
        do {
            _ = try ConfigurationYAML.compose(text)
        } catch is UnusableKeyError {
            return .unusableKey
        } catch is NestingTooDeepError {
            return .nestedTooDeep
        } catch {
            return .notYAML
        }
        return .notYAML
    }

    /// Whether `message`, from a lint that failed, gives this config's problem as the reason.
    /// The `swiftlint` command doesn't say which file it is about.
    func isReason(in message: String) -> Bool {
        if let error = problem.swiftLintError { return message.contains(error) }
        let others = ["cannot be used in combination with", "Multiple configurations found", "Cannot parse YAML"]
        return message.contains("Could not read configuration") && !others.contains { message.contains($0) }
    }
}
