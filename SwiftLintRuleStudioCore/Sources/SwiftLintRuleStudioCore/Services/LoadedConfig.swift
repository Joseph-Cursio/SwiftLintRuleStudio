//
//  LoadedConfig.swift
//  SwiftLintRuleStudio
//

import Foundation
import SwiftLintCLISeam

/// What reading a config file gave ``ConfigTreeDiscovery``.
struct LoadedConfig {
    let config: YAMLConfig?
    let parseError: String?
    /// See ``DiscoveredConfig/failsInSwiftLint``.
    let failsInSwiftLint: Bool

    /// A config with no file to read: a remote one SwiftLint hasn't fetched yet.
    static let absent = Self(config: nil, parseError: nil, failsInSwiftLint: false)

    /// `isRoot` says whether `file` is the workspace's own config, the only one the app saves.
    static func read(_ file: URL, isRoot: Bool = false) -> Self {
        do {
            return Self(
                config: isRoot
                    ? try YAMLConfigurationEngine.loadConfig(at: file)
                    : try YAMLConfigurationEngine.loadConfigWithoutOldRules(at: file),
                parseError: nil,
                failsInSwiftLint: false
            )
        } catch {
            return Self(config: nil, parseError: error.localizedDescription, failsInSwiftLint: !swiftLintLoads(file))
        }
    }

    /// Whether SwiftLint gets past `file`: it fails on text it can't open, that isn't YAML or
    /// that has a list for a key, but reads YAML that holds no mapping — a list, say — as an
    /// empty config. Text nested deeper than ``ConfigurationYAML`` reads counts as failing too,
    /// though SwiftLint crashes only from some hundreds of levels on.
    private static func swiftLintLoads(_ file: URL) -> Bool {
        do {
            _ = try ConfigurationYAML.load(String(contentsOf: file, encoding: .utf8))
            return true
        } catch {
            return false
        }
    }
}
