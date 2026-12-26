//
//  ConfigReferenceGraph.swift
//  SwiftLintRuleStudio
//
//  How the root config and the configs it pulls in name each other, and what SwiftLint makes of it.
//

import Foundation
import SwiftLintCLISeam

/// The `parent_config` and `child_config` references among the root config and the configs it pulls in,
/// which SwiftLint takes only when they put the configs in a line.
///
/// SwiftLint follows both references of every config it gets to (`Configuration.FileGraph`), so a
/// parent's own `child_config` counts, and so does a reference to a file that isn't there. It tells local
/// configs apart by path alone. It also drops them all when it can't use one of them.
nonisolated struct ConfigReferenceGraph: Sendable {
    private struct Reference: Sendable {
        let parent: String
        let child: String
        /// The config that names the other one.
        let source: String
        /// Whether SwiftLint takes the child for another config than the one of that name.
        var isApart = false
    }

    /// Which of the two a reference names.
    enum End: Sendable {
        case parent, child
    }

    private let root: String
    private let workingDirectory: String
    private let mutualReferences: MutualReferences
    private var references: [Reference] = []
    /// The folder of the first config that names each one.
    private var foldersNaming: [String: String] = [:]
    /// Two configs that name each other where SwiftLint may count that twice; see
    /// ``add(parent:child:namedBy:in:remote:)``.
    private var unsteadyPair: [String]?
    /// Why SwiftLint rejects one of the configs by itself.
    private var configRejection: RootConfigurationRejection?

    /// A graph of nothing but the root config, at the path `root`. SwiftLint runs in `workspace`. When that is
    /// under `/private`, the `swiftlint` command has the prefix in the working directory alone, not in the configs'
    /// paths. The SwiftLint built into the app has it there only for a workspace opened through a symlink, or by a
    /// path written with `/private`.
    init(
        root: String,
        workspace: String,
        hasPrivatePrefix: Bool,
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) {
        self.root = root
        self.mutualReferences = mutualReferences
        workingDirectory = (hasPrivatePrefix ? "/private" : "") + workspace
        foldersNaming[root] = workingDirectory
    }

    /// Checks the config at `path` by itself, whose keys are `keys`, or nil when it can't be read.
    ///
    /// Two things pass. The root config's own clash of `only_rules` is measured as the app will repair it, and
    /// a config it pulls in that can't be read stops the simulation when it is loaded.
    mutating func check(_ keys: RawConfigKeys?, at path: String) {
        guard let keys else {
            if path == root { reject(.unreadable(path)) }
            return
        }
        check(ruleConfiguredTwice: keys.ruleConfiguredTwice, hasOnlyRulesConflict: keys.hasOnlyRulesConflict, at: path)
    }

    /// The same for one that can be read.
    mutating func check(ruleConfiguredTwice: String?, hasOnlyRulesConflict: Bool, at path: String) {
        if let rule = ruleConfiguredTwice {
            reject(.rule(rule, configuredTwiceIn: path))
        } else if hasOnlyRulesConflict, path != root {
            reject(.onlyRulesConflict(path))
        }
    }

    /// Records why SwiftLint rejects one of the configs by itself. The first reason stays.
    mutating func reject(_ rejection: RootConfigurationRejection) {
        configRejection = configRejection ?? rejection
    }

    /// Records that `source`, one of the two, names the other: `parent` in `parent_config`, or `child` in
    /// `child_config`. Call it for `source` once something has named that. `folder` is the one `source` names
    /// configs from, its own unless given.
    ///
    /// Two configs may name each other as parent and child, which says the same thing twice. But SwiftLint
    /// keeps the references in a set whose hash takes in the folder a config was named from, and equality
    /// doesn't. When the first of the two was named from another folder than the working directory, the second
    /// reference is taken for the first on some runs, for another on others, and now and then Swift
    /// stops SwiftLint for the mismatch. Under `/private` that is any but the root config. The SwiftLint built
    /// into the app always takes it for the first: see ``MutualReferences``.
    ///
    /// `remote` says which of the two is the named one, where that is a remote config. Of two such, SwiftLint counts
    /// it twice on some runs anyway: what their hash takes in changes once the file is there. And there the folder
    /// counts for equality too. One that was first named from another folder than the working directory is another
    /// config when it is named again, so the two are always refused. So is a way back to it through `parent_config`,
    /// but one through `child_config` ends there.
    mutating func add(
        parent: String,
        child: String,
        namedBy source: String,
        in folder: String? = nil,
        remote: End? = nil
    ) {
        let named = source == parent ? child : parent
        let isApart = remote != nil && foldersNaming[named].map { $0 != workingDirectory } == true
        if let known = references.first(where: { $0.parent == parent && $0.child == child && !$0.isApart }) {
            if isApart {
                reject(.namedBothWays([parent, child], onEveryRun: true))
            } else if mutualReferences == .usedOnSomeRuns,
                      remote != nil || foldersNaming[known.source] != workingDirectory {
                unsteadyPair = [parent, child]
            }
            return
        }
        if isApart, remote == .child {
            references.append(Reference(parent: parent, child: child, source: source, isApart: true))
            return
        }
        references.append(Reference(parent: parent, child: child, source: source))
        if foldersNaming[named] == nil { foldersNaming[named] = folder ?? Self.folder(of: source) }
    }

    /// Why SwiftLint drops the configuration these configs make up, or nil when it uses it.
    var rejection: RootConfigurationRejection? { configRejection ?? referencesRejection }

    private var referencesRejection: RootConfigurationRejection? {
        for reference in references {
            let parents = reference.isApart ? [] : references
                .filter { $0.child == reference.child && !$0.isApart }.map(\.parent)
            if parents.count > 1 { return .severalParents(reference.child, parents: parents) }
            let children = references.filter { $0.parent == reference.parent }.map(\.child)
            if children.count > 1 { return .severalChildren(reference.parent, children: children) }
        }
        // Each has one parent and one child at most, so a way back to the start is the only cycle there can be.
        // The root config comes first, to be named first.
        for start in [root] + references.map(\.parent) {
            var cycle = [start]
            while let next = references.first(where: { $0.parent == cycle.last && !$0.isApart })?.child {
                if next == start { return .cycle(cycle) }
                guard !cycle.contains(next) else { break }
                cycle.append(next)
            }
        }
        return unsteadyPair.map { .namedBothWays($0, onEveryRun: false) }
    }

    private static func folder(of path: String) -> String {
        URL(fileURLWithPath: path).deletingLastPathComponent().path
    }
}
