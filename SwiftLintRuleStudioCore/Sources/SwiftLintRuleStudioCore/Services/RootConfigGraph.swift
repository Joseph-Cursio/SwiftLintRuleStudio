//
//  RootConfigGraph.swift
//  SwiftLintRuleStudio
//
//  The configs the root config pulls in, and whether SwiftLint takes them
//

import Foundation
import SwiftLintCLISeam

/// The configs the root config pulls in with `parent_config` and `child_config`.
///
/// SwiftLint follows `parent_config` up from the root and `child_config` down
/// from it, each reference read relative to the folder of the config that
/// writes it; a remote config's, relative to the folder of the config that
/// pulled it in. The chain must be linear — SwiftLint refuses a config with two
/// parents or two children — so following one key each way finds all of it. The
/// other key of each config is only recorded, for ``references`` to tell whether
/// SwiftLint refuses them all: whatever it names but the config it was reached from
/// is a second parent or child.
///
/// A reference to one of the workspace's `.swiftlint.yml` files places it in
/// the chain. Any other file — outside the workspace, or under another name —
/// is read as a referenced config, and so is a remote one, from the copy
/// SwiftLint keeps in the workspace. The walk stops at a file that doesn't
/// exist, which SwiftLint ignores; at a remote config it hasn't fetched yet,
/// whose references can't be read; at a local reference in a remote config,
/// which SwiftLint refuses; and where the chain comes back on itself. A nested
/// config's own references are not followed: SwiftLint ignores them. A local
/// reference can hold environment variables or start with `~/` (``LinkedConfigPath``).
struct RootConfigGraph {
    /// What SwiftLint goes by in a config when it builds the chain, as it reads it.
    struct Links {
        var parentConfig: String?
        var childConfig: String?
        var hasOnlyRulesConflict = false
        var ruleConfiguredTwice: String?

        init(_ keys: RawConfigKeys) {
            parentConfig = keys.parentConfig
            childConfig = keys.childConfig
            hasOnlyRulesConflict = keys.hasOnlyRulesConflict
            ruleConfiguredTwice = keys.ruleConfiguredTwice
        }

        /// The references alone, of a root config that may differ from the file. What is wrong with the config by
        /// itself says nothing of the ones it pulls in.
        init(referencesOf config: YAMLConfig) {
            func text(_ key: String) -> String? {
                config.passthroughNodes[key].flatMap(ConfigurationYAML.text)
            }
            parentConfig = text("parent_config")
            childConfig = text("child_config")
        }
    }

    /// A config on the walk, as the walk needs it.
    private struct Node {
        /// Its path, or its address with the variables filled in.
        let name: String
        /// Nil when the config can't be read.
        let links: Links?
        /// The folder SwiftLint reads the config's references from.
        let folder: URL
        let isRemote: Bool
    }

    /// Names local configs by the path SwiftLint has for them. It runs in the workspace's folder, whose path has no
    /// symlink in it then, while the user can have opened the workspace through one. It goes by the path a config
    /// names: one written out through the symlink is another file to it, even when it leads to the same one.
    private struct Names {
        private let opened: String
        /// The workspace's folder.
        let workspace: String
        /// Whether the path the workspace is open at has the `/private` that `URL` takes off.
        let isWrittenWithPrivate: Bool

        init(workspaceRoot: URL) {
            opened = workspaceRoot.standardizedFileURL.path
            workspace = workspaceRoot.resolvingSymlinksInPath().standardizedFileURL.path
            isWrittenWithPrivate = workspaceRoot.path == "/private" + opened
        }

        /// Whether SwiftLint gets another path for the files than for the folder it runs in: one with a symlink in it,
        /// or with letters in the other case. One that only lacks the `/private` in front doesn't count.
        var isOpenedByAnotherPath: Bool {
            StoredSpelling.realPath(of: URL(fileURLWithPath: opened))
                .map { $0 != opened && $0 != "/private" + opened } ?? false
        }

        /// Where `..` in the root config leads from.
        var folder: URL { URL(fileURLWithPath: workspace, isDirectory: true) }

        func name(of file: URL) -> String { file.standardizedFileURL.path }

        /// `file` below the workspace's real path, if it is in the workspace, to show it to the user.
        private func real(_ file: URL) -> String {
            let path = file.standardizedFileURL.path
            guard path == opened || path.hasPrefix(opened + "/") else { return path }
            return workspace + path.dropFirst(opened.count)
        }

        /// `folder` below the workspace's real path, if it is in the workspace.
        func realFolder(_ folder: URL) -> URL { URL(fileURLWithPath: real(folder), isDirectory: true) }

        /// The path of `file` from the workspace's folder, as a config there would have it.
        func relativePath(of file: URL) -> String {
            ConfigTreeDiscovery.path(of: URL(fileURLWithPath: real(file)), from: folder)
        }
    }

    private struct Reference {
        let written: String
        /// See ``Node/name``.
        let name: String
        /// Where it is, unless it is remote.
        let file: URL?
    }

    typealias Key = ConfigReferenceGraph.End

    /// Each known config's place in the chain counted from the root, by name; see ``position(of:)``.
    private var positions: [String: Int] = [:]
    /// The others. See ``ConfigTree/referencedConfigs``.
    private(set) var referenced: [DiscoveredConfig] = []
    /// The first remote config, in the order SwiftLint gets to them, that it has no copy to use of, with its variables
    /// filled in. SwiftLint gets no further when it can't fetch it. Nil if something else stops SwiftLint before that.
    private(set) var remoteWithoutCopy: String?
    /// Whether SwiftLint gets no further than the configs followed so far, because of what is in one of them.
    private var isStopped = false
    /// The local files looked for, found or not.
    private(set) var files: [URL] = []
    private var references: ConfigReferenceGraph
    /// Whether the root config has `only_rules` beside `opt_in_rules` or `disabled_rules`.
    private let ownListsClash: Bool
    /// Why SwiftLint finds the root config once more, as the config of the workspace's folder, when it has dropped
    /// these configs, or nil if it doesn't. It compares the folder it runs in with those of the files. In a workspace
    /// under `/private` only the first has that prefix, and in one opened through a symlink only the others have the
    /// symlink. With something wrong in the root config itself, it stops there with an error instead.
    let rootAloneCause: RootConfigAloneCause?
    /// How the remote configs are written, by name. A variable may well hold a token.
    private var writtenAddresses: [String: String] = [:]
    /// See ``RemoteConfigFetches/failure(in:)``.
    private let failedFetch: String?
    let configPath: URL
    private let workspaceRoot: URL
    private let names: Names
    private let rootName: String

    /// The graph of the root config at `configPath`, which has `links`. `known` has the workspace's own configs, and
    /// `copies` the files of another version of the project. `failedFetch` is the remote config that SwiftLint is known
    /// to have failed to fetch, and `mutualReferences` what the backend's SwiftLint does with configs that name each
    /// other.
    init(
        of links: Links?,
        at configPath: URL,
        workspaceRoot: URL,
        known: [URL] = [],
        copies: ConfigFileCopies = ConfigFileCopies(),
        failedFetch: String? = nil,
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) {
        names = Names(workspaceRoot: workspaceRoot)
        let knownByName = Dictionary(known.map { [names] in (names.name(of: $0), $0) }) { first, _ in first }
        let root = Node(
            name: names.name(of: names.folder.appendingPathComponent(configPath.lastPathComponent)),
            links: links,
            folder: names.folder,
            isRemote: false
        )
        self.configPath = configPath
        self.workspaceRoot = workspaceRoot
        self.failedFetch = failedFetch
        rootName = root.name
        let isUnderPrivate = MirrorScope.isUnderPrivate(workspaceRoot)
        references = ConfigReferenceGraph(
            root: root.name,
            workspace: names.workspace,
            hasPrivatePrefix: isUnderPrivate
                && (mutualReferences == .usedOnSomeRuns || names.isOpenedByAnotherPath || names.isWrittenWithPrivate),
            mutualReferences: mutualReferences
        )
        ownListsClash = links?.hasOnlyRulesConflict == true
        rootAloneCause = if links == nil || ownListsClash || links?.ruleConfiguredTwice != nil {
            nil
        } else if isUnderPrivate {
            .underPrivate
        } else {
            names.isOpenedByAnotherPath ? .openedByAnotherPath : nil
        }
        check(root)
        var visited: Set<String> = [root.name]
        // SwiftLint follows the child first, which counts for a remote config that is named twice.
        for (key, otherKey, step) in [(Key.child, Key.parent, 1), (.parent, .child, -1)] {
            var current = root
            var position = 0
            while let reference = self.reference(key, of: current) {
                position += step
                record(reference, key, of: current)
                guard !current.isRemote || reference.file == nil, visited.insert(reference.name).inserted,
                      let next = follow(reference, from: current, at: position, known: knownByName, copies: copies)
                else { break }
                current = next
                check(current)
                if let other = self.reference(otherKey, of: current) {
                    record(other, otherKey, of: current)
                    // SwiftLint follows this one as well, and refuses the configs for it afterwards.
                    if !visited.contains(other.name) { isStopped = true }
                }
            }
        }
        referenced.sort { ($0.rootGraphPosition ?? 0) < ($1.rootGraphPosition ?? 0) }
    }

    /// Why SwiftLint drops these configs, the root config with them, or nil when it uses them as far as the way they
    /// name each other goes. Neither a file it can't read (``DiscoveredConfig/failsInSwiftLint``) nor clashing lists in
    /// the root config itself, which the app offers to repair, count here. Nor does a remote config that couldn't be
    /// fetched: it may be there next time, with nothing changed in the files.
    var rejection: RootConfigurationRejection? { references.rejection }

    /// The same, with a remote config that SwiftLint couldn't fetch when it last linted, and still has no copy of.
    private var rejectionSoFar: RootConfigurationRejection? {
        guard rejection?.dropsOnEveryRun != true, let failedFetch, failedFetch == remoteWithoutCopy else {
            return rejection
        }
        return .notFetched(failedFetch)
    }

    /// The same for the user, with the root config's own clashing lists. Those count on every run.
    var problem: RootConfigurationProblem? {
        var reason = rejectionSoFar
        if ownListsClash, reason?.dropsOnEveryRun != true { reason = .onlyRulesConflict(rootName) }
        return reason.map(problem)
    }

    /// What the user has to know when the app doesn't offer to repair it: as ``problem``, but with the pulled-in files
    /// SwiftLint can't read, and without the root config's own clashing lists. With those it never uses the
    /// configuration, so a reason that holds on some runs only says nothing then.
    var problemBeyondRepair: RootConfigurationProblem? {
        let unreadable = referenced.filter(\.failsInSwiftLint).map(\.relativePath)
        guard unreadable.isEmpty else {
            return RootConfigurationProblem(
                dropsOnEveryRun: true,
                explanation: unreadable.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
                    + " can't be opened, or \(unreadable.count == 1 ? "isn't" : "aren't") valid YAML.",
                rootAloneCause: rootAloneCause
            )
        }
        guard let reason = rejectionSoFar, reason.dropsOnEveryRun || !ownListsClash else { return nil }
        return problem(reason)
    }

    private func problem(_ rejection: RootConfigurationRejection) -> RootConfigurationProblem {
        RootConfigurationProblem(
            dropsOnEveryRun: rejection.dropsOnEveryRun,
            explanation: rejection.explanation(from: names.workspace, writtenAddresses: writtenAddresses),
            rootAloneCause: rootAloneCause
        )
    }

    /// The place of one of the known configs in the chain; see ``DiscoveredConfig/rootGraphPosition``.
    func position(of config: URL) -> Int? { positions[names.name(of: config)] }

    // MARK: - The walk

    private func reference(_ key: Key, of node: Node) -> Reference? {
        guard let written = key == .parent ? node.links?.parentConfig : node.links?.childConfig else { return nil }
        // A variable can hold a remote config's address too.
        let filled = ConfigPathVariables.fill(written, workspaceRoot: workspaceRoot)
        if filled.hasPrefix("http://") || filled.hasPrefix("https://") {
            return Reference(written: written, name: filled, file: nil)
        }
        let file = LinkedConfigPath.file(filled, in: node.folder, workspaceRoot: workspaceRoot)
        return Reference(written: written, name: names.name(of: file), file: file)
    }

    private mutating func record(_ reference: Reference, _ key: Key, of node: Node) {
        if reference.file == nil {
            writtenAddresses[reference.name] = writtenAddresses[reference.name] ?? reference.written
        } else if node.isRemote {
            references.reject(.remoteNamesLocal(node.name, local: reference.written))
            isStopped = true
            return
        }
        references.add(
            parent: key == .parent ? reference.name : node.name,
            child: key == .parent ? node.name : reference.name,
            namedBy: node.name,
            in: names.name(of: node.folder),
            remote: reference.file == nil ? key : nil
        )
    }

    private mutating func check(_ node: Node) {
        guard let links = node.links else { return }
        references.check(
            ruleConfiguredTwice: links.ruleConfiguredTwice,
            hasOnlyRulesConflict: links.hasOnlyRulesConflict,
            at: node.name
        )
    }

    /// Reads the config `reference` names, or gives nil when there is none.
    private mutating func follow(
        _ reference: Reference,
        from node: Node,
        at position: Int,
        known: [String: URL],
        copies: ConfigFileCopies
    ) -> Node? {
        guard let file = reference.file else {
            let cached = ConfigTreeDiscovery.remoteConfigCacheURL(for: reference.name, in: workspaceRoot)
            let url = URL(string: reference.name)
            // SwiftLint doesn't look for a copy when the address isn't valid. That of another can have the same name.
            if !isStopped, url == nil || !FileManager.default.fileExists(atPath: cached.path) {
                remoteWithoutCopy = reference.name
                isStopped = true
            }
            guard let url else { return nil }
            let remote = ConfigTreeDiscovery.remoteConfig(
                at: url,
                // Not filled in: a variable may well hold a token.
                written: reference.written,
                cachedAt: cached,
                pulledInFrom: names.realFolder(node.folder),
                position: position
            )
            referenced.append(remote)
            isStopped = isStopped || remote.failsInSwiftLint
            return Node(name: reference.name, links: Self.links(in: cached), folder: node.folder, isRemote: true)
        }
        if let config = known[reference.name] {
            positions[reference.name] = position
            return Node(
                name: reference.name,
                links: Self.links(in: config),
                folder: config.deletingLastPathComponent(),
                isRemote: false
            )
        }
        files.append(file)
        guard let source = copies.source(of: file) else { return nil }
        let loaded = LoadedConfig.read(source)
        isStopped = isStopped || loaded.failsInSwiftLint
        referenced.append(ConfigTreeDiscovery.referencedFile(
            at: file,
            loaded: loaded,
            position: position,
            folder: names.realFolder(file.deletingLastPathComponent()),
            relativePath: names.relativePath(of: file)
        ))
        return Node(
            name: reference.name,
            links: Self.links(in: source),
            folder: file.deletingLastPathComponent(),
            isRemote: false
        )
    }

    /// Those of the config at `file`, or nil when it can't be read.
    static func links(in file: URL) -> Links? {
        RawConfigKeys.read(file).map { Links($0) }
    }
}
