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

    /// Whether `config` is the file at `root`, or leads to it through links: a folder on the way to it is
    /// one, or the file itself.
    ///
    /// SwiftLint knows the root config by its path alone, so it takes it for a nested config where it meets
    /// it at another. It is the same file all the same: once a rule is on in it, it is on there too. A link
    /// is followed one step at a time, as the file at `root` may be a link itself, and what lies past that
    /// isn't the root config: Enable puts a file in the link's place.
    static func leads(_ config: URL, to root: URL) -> Bool {
        let rootPath = inRealFolder(root.path)
        var path = inRealFolder(config.path)
        for _ in 0..<MAXSYMLINKS {
            if path == rootPath { return true }
            guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else {
                return false
            }
            let folder = URL(fileURLWithPath: path).deletingLastPathComponent().path
            path = inRealFolder(destination.hasPrefix("/") ? destination : folder + "/" + destination)
        }
        return false
    }

    /// `path` with the folder holding the file by its real path, and the file, not followed when it is a
    /// link, by its own name: each as the disk spells it.
    private static func inRealFolder(_ path: String) -> String {
        let file = URL(fileURLWithPath: path)
        guard let real = realpath(file.deletingLastPathComponent().path, nil) else { return path }
        defer { free(real) }
        return MirrorPaths.asOnDisk([file.lastPathComponent], under: String(cString: real))
    }
}
