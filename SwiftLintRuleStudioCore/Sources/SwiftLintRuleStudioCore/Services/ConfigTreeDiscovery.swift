//
//  ConfigTreeDiscovery.swift
//  SwiftLintRuleStudio
//
//  Walks a workspace for every `.swiftlint.yml`, parses each, and links them
//  into a ``ConfigTree`` by directory nesting. This is the data layer behind the
//  Config Tree view and the per-folder resolved-config inspector.
//  See docs/nested-config-visibility.md.
//

import Foundation
import SwiftLintCLISeam

/// Discovers the nested `.swiftlint.yml` configuration tree for a workspace.
public struct ConfigTreeDiscovery {
    /// The canonical SwiftLint configuration file name. SwiftLint always looks
    /// for this exact name when resolving nested configs.
    nonisolated public static let configFileName = ".swiftlint.yml"

    /// Creates a discovery service.
    nonisolated public init() {
        // Declared only to make the initializer public.
    }

    // MARK: - File discovery

    /// Finds every `.swiftlint.yml` under `workspaceRoot`, skipping build,
    /// dependency, and metadata directories (``DefaultExclusions/directories``).
    ///
    /// `.swiftlint.yml` is a hidden file, so the enumerator cannot skip hidden
    /// files; instead excluded directories are pruned by name as they are met.
    /// Returns the configs sorted by path so the root sorts first.
    public static func configFileURLs(in workspaceRoot: URL) -> [URL] {
        let fileManager = FileManager.default
        let excludedDirectories = Set(DefaultExclusions.directories)

        guard let enumerator = fileManager.enumerator(
            at: workspaceRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else {
            return []
        }

        var results: [URL] = []
        for case let url as URL in enumerator {
            let isDirectory = (try? url.resourceValues(
                forKeys: [.isDirectoryKey]
            ).isDirectory) ?? false

            if isDirectory {
                if excludedDirectories.contains(url.lastPathComponent) {
                    enumerator.skipDescendants()
                }
                continue
            }

            if url.lastPathComponent == configFileName {
                results.append(url)
            }
        }

        return results.sorted { $0.path < $1.path }
    }

    // MARK: - Tree discovery

    /// Discovers and parses the full config tree for `workspaceRoot`.
    ///
    /// Each `.swiftlint.yml` is parsed with ``YAMLConfigurationEngine``; a config
    /// that fails to parse is still included as a node, with its
    /// ``DiscoveredConfig/parseError`` set so the UI can surface it rather than
    /// silently dropping it. `failedFetch` is what ``RemoteConfigFetches/failure(in:)`` has for the workspace, and
    /// `mutualReferences` what the backend has.
    ///
    /// The workspace may have been opened through a symlink. SwiftLint runs in the real folder then, so the tree has
    /// real paths: walking the link itself finds nothing, and `..` in a config leads elsewhere from there.
    public func discover(
        in openedFolder: URL,
        failedFetch: String? = nil,
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) -> ConfigTree {
        let workspaceRoot = openedFolder.resolvingSymlinksInPath()
        let rootComponents = workspaceRoot.standardizedFileURL.pathComponents
        let urls = Self.configFileURLs(in: workspaceRoot)

        let pendings = urls.map { url in
            Self.parse(url: url, rootComponents: rootComponents)
        }
        let root = pendings.first(where: \.isRoot)
        let rootGraph = root.map { root in
            RootConfigGraph(
                of: RootConfigGraph.links(in: root.configPath),
                at: root.configPath,
                workspaceRoot: openedFolder,
                known: urls,
                failedFetch: failedFetch,
                mutualReferences: mutualReferences
            )
        }

        let configs = pendings.map { pending -> DiscoveredConfig in
            DiscoveredConfig(
                configPath: pending.configPath,
                directoryPath: pending.directoryPath,
                relativePath: pending.relativePath,
                depth: pending.depth,
                isRoot: pending.isRoot,
                parentID: Self.parentID(for: pending, among: pendings),
                config: pending.config,
                parseError: pending.parseError,
                summary: pending.config.map(Self.summarize) ?? .empty,
                rootGraphPosition: rootGraph?.position(of: pending.configPath),
                failsInSwiftLint: pending.failsInSwiftLint
            )
        }

        return ConfigTree(
            workspaceRoot: workspaceRoot,
            configs: configs,
            referencedConfigs: rootGraph?.referenced ?? [],
            rootProblem: rootGraph?.problem,
            rootAloneCause: rootGraph?.rootAloneCause
        )
    }

    /// Where SwiftLint keeps its copy of the remote config at `reference`; see ``RemoteConfigCache``.
    public static func remoteConfigCacheURL(for reference: String, in workspaceRoot: URL) -> URL {
        RemoteConfigCache.url(for: reference, in: workspaceRoot)
    }

    // MARK: - Internals

    /// A config's path/parse information before parent links are resolved.
    private struct PendingConfig {
        let configPath: URL
        let directoryPath: URL
        /// Path components of the governed directory (used for ancestor lookup).
        let directoryComponents: [String]
        let relativePath: String
        let depth: Int
        let isRoot: Bool
        let config: YAMLConfig?
        let parseError: String?
        /// See ``DiscoveredConfig/failsInSwiftLint``.
        let failsInSwiftLint: Bool
    }

    private static func parse(url: URL, rootComponents: [String]) -> PendingConfig {
        let components = url.standardizedFileURL.pathComponents
        let directoryComponents = Array(components.dropLast())
        // Components below the workspace root, e.g. ["Tests", ".swiftlint.yml"].
        let relativeComponents = Array(components.suffix(
            from: min(rootComponents.count, components.count)
        ))
        let relativePath = relativeComponents.isEmpty
            ? configFileName
            : relativeComponents.joined(separator: "/")
        let depth = max(0, directoryComponents.count - rootComponents.count)
        let isRoot = depth == 0
        let loaded = LoadedConfig.read(url, isRoot: isRoot)

        return PendingConfig(
            configPath: url,
            directoryPath: url.deletingLastPathComponent(),
            directoryComponents: directoryComponents,
            relativePath: relativePath,
            depth: depth,
            isRoot: isRoot,
            config: loaded.config,
            parseError: loaded.parseError,
            failsInSwiftLint: loaded.failsInSwiftLint
        )
    }

    /// Resolves a config's parent: the discovered config in the *nearest*
    /// ancestor directory.
    ///
    /// Self-exclusion compares paths, which is what it always meant. It used to compare a minted
    /// `UUID` that existed for no other purpose — two configs are the same config when they are the
    /// same file.
    private static func parentID(
        for pending: PendingConfig,
        among all: [PendingConfig]
    ) -> URL? {
        var nearest: PendingConfig?
        let nodeComponents = pending.directoryComponents

        for candidate in all where candidate.configPath != pending.configPath {
            let ancestorComponents = candidate.directoryComponents
            guard ancestorComponents.count < nodeComponents.count else { continue }
            guard Array(nodeComponents.prefix(ancestorComponents.count)) == ancestorComponents else {
                continue
            }
            if let current = nearest {
                if ancestorComponents.count > current.directoryComponents.count {
                    nearest = candidate
                }
            } else {
                nearest = candidate
            }
        }

        return nearest?.configPath
    }

    /// The configs `config`, the root config read from `configPath`, pulls in, without a walk of the workspace.
    /// `copies` has those of another version of the project. `areUsed` is false when SwiftLint drops them all, for how
    /// they name each other or for what is in one of them (see ``RootConfigGraph/rejection``). What is wrong with
    /// `config` by itself doesn't count.
    static func linkedConfigs(
        of config: YAMLConfig,
        at configPath: URL,
        copies: ConfigFileCopies = ConfigFileCopies()
    ) -> (configs: [DiscoveredConfig], areUsed: Bool) {
        let workspaceRoot = configPath.deletingLastPathComponent()
        let graph = RootConfigGraph(
            of: .init(referencesOf: config),
            at: configPath,
            workspaceRoot: workspaceRoot,
            copies: copies
        )
        return (graph.referenced, graph.rejection?.dropsOnEveryRun != true)
    }

    /// The local files `config` pulls in, as far as they can be followed, with the ones that aren't there.
    static func linkedFiles(of config: YAMLConfig, at configPath: URL, copies: ConfigFileCopies) -> [URL] {
        let workspaceRoot = configPath.deletingLastPathComponent()
        return RootConfigGraph(
            of: .init(referencesOf: config),
            at: configPath,
            workspaceRoot: workspaceRoot,
            copies: copies
        ).files
    }

    /// `url`'s path from the folder `base`, climbing out of it with `..` where it
    /// lies outside, as a config in `base` would name it: `../../.swiftlint.yml`.
    /// `.` for `base` itself.
    nonisolated static func path(of url: URL, from base: URL) -> String {
        let baseComponents = base.standardizedFileURL.pathComponents
        let components = url.standardizedFileURL.pathComponents
        let common = zip(baseComponents, components).prefix { $0 == $1 }.count
        let path = Array(repeating: "..", count: baseComponents.count - common) + components.dropFirst(common)
        return path.isEmpty ? "." : path.joined(separator: "/")
    }
}
