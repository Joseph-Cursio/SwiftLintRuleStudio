//
//  WorkspaceMirrorPlan+RootConfiguration.swift
//  SwiftLintRuleStudio
//
//  Telling the root config when a link leads to it from another path.
//

import Foundation

nonisolated extension WorkspaceMirrorPlan {
    /// Finds the ``repeatedConfigPaths``, and puts the root config and those it pulls in last. A path
    /// that differs from one of theirs may still lead to the same file in the mirror, in another case or
    /// through a link the mirror has too, and that file is to hold what is written for theirs.
    mutating func settleRootConfiguration() {
        let ownPaths = referencedConfigPaths.union([lintRoot + "/" + ConfigTreeDiscovery.configFileName])
        let others = configs.filter { !ownPaths.contains($0.path) }
        configs = others + configs.filter { ownPaths.contains($0.path) }
        let root = URL(fileURLWithPath: workspaceRoot).appendingPathComponent(ConfigTreeDiscovery.configFileName)
        repeatedConfigPaths = Set(others.filter { Self.leads($0.source, to: root) }.map(\.path))
    }

    /// Whether `config` and `root` are one file, as links lead to it from either: a folder on the way is one, or
    /// the file itself.
    ///
    /// SwiftLint knows the root config by its path alone, so it takes it for a nested config where it meets
    /// it at another. It is the same file all the same: once a rule is on in it, it is on there too. That goes for
    /// what a root config that is a link leads to as well, since Enable writes to that file and leaves the link.
    static func leads(_ config: URL, to root: URL) -> Bool {
        guard let file = ConfigurationLink.file(from: root.path) else { return false }
        return ConfigurationLink.file(from: config.path) == file
    }
}
