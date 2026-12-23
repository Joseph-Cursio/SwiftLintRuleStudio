//
//  RawConfigKeys.swift
//  SwiftLintRuleStudio
//
//  The keys of a `.swiftlint.yml` that decide which files SwiftLint lints, read as SwiftLint
//  reads them.
//

import Foundation
import Yams

/// The keys of a config that decide which files SwiftLint lints, which other configs it loads,
/// and which custom rules it defines, read from the raw YAML.
///
/// `YAMLConfigurationEngine` reads `included` and `excluded` the same way, but it is bound to
/// the main actor, and the mirror is planned off it; so the few keys the plan needs are read
/// here, as SwiftLint reads them: a list of strings, or one string as a list of one.
nonisolated struct RawConfigKeys: Sendable {
    let excluded: [String]
    let included: [String]
    let parentConfig: String?
    let childConfig: String?
    /// The names `custom_rules` defines: SwiftLint reports each one's violations under its own
    /// name, not `custom_rules`.
    let customRuleIds: [String]
    /// Whether it has `only_rules` beside `opt_in_rules` or `disabled_rules`, which SwiftLint rejects.
    let hasOnlyRulesConflict: Bool
    /// A rule with settings under more than one of its names, which SwiftLint rejects.
    let ruleConfiguredTwice: String?
    /// Whether SwiftLint surely reads the keys that decide the files the same. Not when one holds
    /// anything but text: SwiftLint ignores a list with a number in it, but reads a `!!set`.
    let isExact: Bool

    /// The keys of the config at `url`, or nil when it can't be read or isn't YAML. SwiftLint takes
    /// one that holds no mapping, only comments say, as an empty one.
    static func read(_ url: URL) -> Self? {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              case .success(let loaded) = Result(catching: { try load(text) }) else { return nil }
        let dictionary = loaded as? [String: Any] ?? [:]
        return Self(
            excluded: strings(dictionary["excluded"]),
            included: strings(dictionary["included"]),
            parentConfig: dictionary["parent_config"] as? String,
            childConfig: dictionary["child_config"] as? String,
            customRuleIds: ((dictionary["custom_rules"] as? [String: Any])?.keys).map { Array($0).sorted() } ?? [],
            hasOnlyRulesConflict: hasOnlyRulesConflict(dictionary),
            ruleConfiguredTwice: ruleConfiguredTwice(dictionary),
            isExact: ["excluded", "included"].allSatisfy { isText(dictionary[$0], orList: true) }
                && ["parent_config", "child_config"].allSatisfy { isText(dictionary[$0], orList: false) }
        )
    }

    /// `text` as SwiftLint's `YamlParser` loads it. YAML takes `yes` for a switch and `0x10`, `1_000` and `1:30`
    /// for numbers, but of those SwiftLint makes a switch only of `true` and `false`, in any case, and a number only
    /// of what Swift reads as one. The others are text to it. Dates and nulls it reads as YAML does.
    /// ``YAMLConfigurationEngine/parseScalarValue(_:)`` does the same.
    private static func load(_ text: String) throws -> Any? {
        var scalars = Constructor.defaultScalarMap
        scalars[.bool] = { ["true": true, "false": false][$0.string.lowercased()] }
        scalars[.int] = { Int($0.string) }
        scalars[.float] = { Double($0.string) }
        return try Yams.load(yaml: text, .default, Constructor(scalars))
    }

    /// SwiftLint reads the deprecated `enabled_rules` only where there is no `opt_in_rules` at all.
    private static func hasOnlyRulesConflict(_ dictionary: [String: Any]) -> Bool {
        let optIn = strings(dictionary["opt_in_rules"] ?? dictionary["enabled_rules"])
        return !strings(dictionary["only_rules"]).isEmpty
            && !(optIn.isEmpty && strings(dictionary["disabled_rules"]).isEmpty)
    }

    private static func ruleConfiguredTwice(_ dictionary: [String: Any]) -> String? {
        Dictionary(grouping: dictionary.keys, by: SwiftLintDeprecations.currentName(of:))
            .filter { $0.value.count > 1 }.keys.min()
    }

    /// Whether `value` is missing, text, or, when `orList`, a list of nothing else.
    private static func isText(_ value: Any?, orList: Bool) -> Bool {
        guard let value, !(value is NSNull), !(value is String) else { return true }
        return orList && (value as? [Any])?.allSatisfy { $0 is String } == true
    }

    /// A key's value as SwiftLint takes it: a list of strings, or one string as a list of one.
    /// A list with anything but strings in it — `2024`, unquoted — SwiftLint doesn't read at
    /// all, so neither is it read here: keeping its strings would apply a list SwiftLint ignores.
    private static func strings(_ value: Any?) -> [String] {
        if let string = value as? String { return [string] }
        guard let list = value as? [Any] else { return [] }
        let strings = list.compactMap { $0 as? String }
        return strings.count == list.count ? strings : []
    }
}
