//
//  YAMLConfigurationEngine+UntouchedFiles.swift
//  SwiftLintRuleStudio
//
//  Reading what a save would change, so that it doesn't.
//

import Foundation
import Yams

extension YAMLConfigurationEngine {
    /// The config at `url`, one the user doesn't change, for a copy that says the same to SwiftLint.
    ///
    /// ``loadConfig(at:)`` reads a file for a save, which leaves out what sets nothing in it: `line_length: {}`,
    /// `line_length: true`, and a block with `enabled: false`. SwiftLint takes the first two for the rule's defaults,
    /// in place of what another config sets, and doesn't know `enabled`. It doesn't know the `rules` block of older
    /// versions of the app either, from which a save makes `disabled_rules`.
    static func loadUntouchedConfig(at url: URL) throws -> YAMLConfig {
        var config = try parse(String(contentsOf: url, encoding: .utf8)) { node in
            try unmodeledRuleKeys(in: node).union(["rules"])
        }
        for (name, settings) in config.rules where !settings.enabled { config.rules[name]?.enabled = true }
        return config
    }

    /// The config at `url`, one the app never saves, for what the app says of its rules: ``loadConfig(at:)``, without
    /// the `rules` block of older versions of the app. A save makes `disabled_rules` of it in the workspace's own
    /// config. In any other file it stays, and SwiftLint doesn't know it.
    static func loadConfigWithoutOldRules(at url: URL) throws -> YAMLConfig {
        guard FileManager.default.fileExists(atPath: url.path) else { return YAMLConfig() }
        return try parse(String(contentsOf: url, encoding: .utf8)) { capitalizedSwitchKeys(in: $0).union(["rules"]) }
    }

    /// The top-level keys that hold a bare switch for a rule, or a block that sets nothing but `enabled`.
    private static func unmodeledRuleKeys(in node: Node) throws -> Set<String> {
        let values = try nodeToDictionary(node).filter { !reservedTopLevelKeys.contains($0.key) }
        return Set(values.filter { _, value in value is Bool }.keys).union(YAMLConfig.emptyBlockRuleKeys(in: values))
    }

    /// The top-level keys that hold a bare `True` or `FALSE`. SwiftLint takes no bare switch for a
    /// rule, so these ride through untouched. In lower case the app has always read one.
    static func capitalizedSwitchKeys(in node: Node) -> Set<String> {
        let switches = passthroughNodes(from: node, modeledKeys: []).filter { _, value in
            guard let scalar = value.scalar, parseScalarValue(scalar) is Bool else { return false }
            return scalar.string != scalar.string.lowercased()
        }
        return Set(switches.keys)
    }
}
