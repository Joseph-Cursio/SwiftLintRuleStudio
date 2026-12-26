//
//  ConfigTreeDiscovery+LinkedRules.swift
//  SwiftLintRuleStudio
//
//  The workspace's own config with what the configs it pulls in say
//

import Foundation
import SwiftLintCLISeam

public extension ConfigTreeDiscovery {
    /// Loads the workspace's own config at `configPath`, knowing the custom rules and the rule lists of the
    /// configs it pulls in: see ``knowingLinkedRules(_:at:)``.
    static func loadConfigKnowingLinkedRules(at configPath: URL) throws -> YAMLConfig {
        try knowingLinkedRules(YAMLConfigurationEngine.loadConfig(at: configPath), at: configPath)
    }

    /// `config`, the workspace's own, read from `configPath`, with the names of the custom rules defined by
    /// the configs it pulls in with `parent_config` and `child_config`, and by those they pull in, and with
    /// their rule lists and settings. SwiftLint merges them all, so an entry in one's lists can name a custom
    /// rule of another, and one can turn off, or set, a rule this file never mentions.
    ///
    /// This reads only those files, not the whole workspace. The rules of a remote config SwiftLint hasn't
    /// fetched yet, or of a file the app can't read, stay unknown. When SwiftLint drops them all, for how they
    /// name each other or for what is in one of them, their lists and settings say nothing. What is wrong with
    /// `config` by itself, such as lists that clash, doesn't count here.
    ///
    /// `copies` has the files of another version of the project.
    static func knowingLinkedRules(
        _ config: YAMLConfig,
        at configPath: URL,
        copies: ConfigFileCopies = ConfigFileCopies()
    ) -> YAMLConfig {
        var knowing = config
        let linked = linkedConfigs(of: config, at: configPath, copies: copies)
        knowing.linkedCustomRuleIds = Set(linked.configs.flatMap { $0.config?.customRuleIds ?? [] })
        let used = linked.areUsed ? linked.configs : []
        knowing.linkedRules = LinkedRuleLists(used)
        // Their folders are real ones, and the workspace may have been opened through a symlink.
        let workspaceRoot = configPath.deletingLastPathComponent().resolvingSymlinksInPath()
        knowing.linkedSettings = LinkedSettings(used, workspaceRoot: workspaceRoot)
        return knowing
    }

    /// Why SwiftLint uses neither the workspace's own config at `configPath` nor those it pulls in, or nil when it
    /// uses them. Two reasons don't count: the config can't be read itself, which the app says when it loads it, or
    /// it has clashing lists of its own, which the app offers to repair (``ConfigRuleListsProblem``). `failedFetch` is
    /// what ``RemoteConfigFetches/failure(in:)`` has for the workspace, and `mutualReferences` what the backend has.
    static func problemBeyondRepair(
        at configPath: URL,
        failedFetch: String? = nil,
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) -> RootConfigurationProblem? {
        guard let links = RootConfigGraph.links(in: configPath) else { return nil }
        let workspaceRoot = configPath.deletingLastPathComponent()
        return RootConfigGraph(
            of: links,
            at: configPath,
            workspaceRoot: workspaceRoot,
            failedFetch: failedFetch,
            mutualReferences: mutualReferences
        ).problemBeyondRepair
    }
}
