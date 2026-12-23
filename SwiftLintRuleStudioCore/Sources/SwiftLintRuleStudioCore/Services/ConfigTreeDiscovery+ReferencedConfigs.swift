//
//  ConfigTreeDiscovery+ReferencedConfigs.swift
//  SwiftLintRuleStudio
//
//  The configs the root config pulls in from beyond the workspace's own, as the tree has them
//

import Foundation

extension ConfigTreeDiscovery {
    /// A file the root config pulls in that isn't one of the workspace's own
    /// `.swiftlint.yml` files.
    static func referencedFile(
        at file: URL,
        loaded: LoadedConfig,
        position: Int,
        workspaceRoot: URL
    ) -> DiscoveredConfig {
        DiscoveredConfig(
            configPath: file,
            directoryPath: file.deletingLastPathComponent(),
            relativePath: path(of: file, from: workspaceRoot),
            depth: 0,
            isRoot: false,
            parentID: nil,
            config: loaded.config,
            parseError: loaded.parseError,
            summary: loaded.config.map(summarize) ?? .empty,
            rootGraphPosition: position,
            origin: .referencedFile,
            failsInSwiftLint: loaded.failsInSwiftLint
        )
    }

    /// A remote config the root config pulls in, as SwiftLint last fetched it into
    /// the workspace; with no config when it hasn't yet. It is shown as `written`.
    static func remoteConfig(
        at url: URL,
        written: String,
        cachedAt cached: URL,
        pulledInFrom folder: URL,
        position: Int
    ) -> DiscoveredConfig {
        let loaded = FileManager.default.fileExists(atPath: cached.path)
            ? LoadedConfig.read(cached)
            : .absent
        return DiscoveredConfig(
            configPath: url,
            directoryPath: folder,
            relativePath: written,
            depth: 0,
            isRoot: false,
            parentID: nil,
            config: loaded.config,
            parseError: loaded.parseError,
            summary: loaded.config.map(summarize) ?? .empty,
            rootGraphPosition: position,
            origin: .remote,
            failsInSwiftLint: loaded.failsInSwiftLint
        )
    }

    static func summarize(_ config: YAMLConfig) -> ConfigSummary {
        ConfigSummary(
            disabledRuleCount: RuleKinds.named(in: config.disabledRules).count,
            optInRuleCount: config.optInRules?.count ?? 0,
            analyzerRuleCount: config.analyzerRules?.count ?? 0,
            configuredRuleCount: config.ruleSettings.count,
            onlyRules: config.usesOnlyRules ? config.onlyRules : nil,
            setsExcluded: !(config.excluded?.isEmpty ?? true),
            setsIncluded: !(config.included?.isEmpty ?? true),
            setsReporter: config.reporter != nil,
            optsInEveryRule: RuleKinds.namesAll(config.optInRules),
            turnsOnEveryAnalyzerRule: RuleKinds.namesAll(config.analyzerRules)
        )
    }
}
