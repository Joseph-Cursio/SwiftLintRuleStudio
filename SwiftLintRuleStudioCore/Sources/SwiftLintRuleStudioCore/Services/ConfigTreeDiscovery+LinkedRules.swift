//
//  ConfigTreeDiscovery+LinkedRules.swift
//  SwiftLintRuleStudio
//
//  The workspace's own config with the custom rules of the configs it pulls in
//

import Foundation

public extension ConfigTreeDiscovery {
    /// Loads the workspace's own config at `configPath`, knowing the custom rules of the configs it pulls
    /// in: see ``knowingLinkedRules(_:at:)``.
    static func loadConfigKnowingLinkedRules(at configPath: URL) throws -> YAMLConfig {
        try knowingLinkedRules(YAMLConfigurationEngine.loadConfig(at: configPath), at: configPath)
    }

    /// `config`, the workspace's own, read from `configPath`, with the names of the custom rules defined by
    /// the configs it pulls in with `parent_config` and `child_config`, and by those they pull in. SwiftLint
    /// merges them all, so an entry in one's lists can name a custom rule of another.
    ///
    /// This reads only those files, not the whole workspace. The rules of a remote config SwiftLint hasn't
    /// fetched yet, or of a file the app can't read, stay unknown.
    static func knowingLinkedRules(_ config: YAMLConfig, at configPath: URL) -> YAMLConfig {
        var knowing = config
        knowing.linkedCustomRuleIds = Set(
            linkedConfigs(of: config, at: configPath).flatMap { $0.config?.customRuleIds ?? [] }
        )
        return knowing
    }
}
