//
//  MirrorScope.swift
//  SwiftLintRuleStudio
//
//  What a simulation mirror must reach beyond the workspace, from the configs that decide it —
//  or why it can't.
//

import Foundation

/// What the mirror must hold beyond the workspace, worked out from the root config and the
/// configs it pulls in.
///
/// The mirror's container stands for a folder holding the workspace — its anchor: the
/// workspace's parent, or the ancestor as far up as a config climbs, up to
/// ``maximumClimb`` levels. The lint root is the path from the anchor down to the workspace,
/// by the folders' own names, so a path climbing out of the workspace — `included:
/// [../Shared]`, `parent_config: ../../.swiftlint.yml` — lands in the container just as it lands
/// beside the real workspace. Anything it can't place that way (an absolute path, one climbing
/// further, a remote config) is refused with ``MirrorUnsupportedSetupError``.
nonisolated struct MirrorScope: Sendable {
    /// Where the mirrors of folders outside the workspace that links point into are kept, in
    /// the container. Not a name a workspace's neighbour is likely to have.
    static let outsideFolderName = ".swiftlint-rule-studio-outside"
    /// The lock a live mirror holds; see ``MirrorLock``.
    static let lockFileName = ".swiftlint-rule-studio.lock"
    /// How many folders above the workspace a config may reach — a monorepo package opened
    /// alone, pulling in the repository's config, climbs two or three.
    static let maximumClimb = 8

    /// The workspace's real path, resolved.
    let workspaceRoot: String
    /// The folder the container stands for: the workspace's parent, or further up.
    let anchor: String
    /// The lint root's path in the container: the folders from the anchor down to the
    /// workspace, by their own names, so an entry that climbs out and back in by name
    /// (`../App/Sources`) still resolves.
    let lintRoot: String
    let reach: MirrorLinkReach
    /// Where SwiftLint starts its walks when it follows every link: each `included` entry, as
    /// ``MirrorLinkReach/towardIncluded(_:)`` holds them, that names folders and isn't itself a
    /// link — a `.swift` pattern it lints without walking, and from a link it walks nothing — or,
    /// with no `included`, the whole workspace (nil).
    let walkRoots: [[String]]?
    /// The `included` entries naming `.swift` files, as ``walkRoots`` holds the rest: SwiftLint
    /// lints them without walking, so it goes through a link on the way to one just once.
    let includedFiles: [[String]]
    /// Folders outside the workspace that `included` entries name, by real path.
    let hostedFolders: [String]
    /// The first symlink to a folder on the way to each folder outside the workspace an
    /// `included` entry names, when a config excludes something. SwiftLint then lists that folder
    /// by its real path, matching exclusions there and reaching it once however many routes lead
    /// there; so the mirror recreates the link and holds what it points at, where that really
    /// is, rather than the folder where the entry spells it.
    let hostedLinks: [String]
    /// The configs the root config pulls in through `parent_config` or `child_config`, where
    /// SwiftLint will look for them; paths relative to the container.
    let referencedConfigs: [WorkspaceMirrorPlan.File]
    /// The root config and the configs it pulls in, by resolved path. SwiftLint looking for a
    /// file's nested config passes over these, as they already make up the configuration.
    let configGraph: Set<String>
    /// What the root config and the configs it pulls in exclude. SwiftLint applies it in the
    /// mirror too: the mirror writes each entry to name its place there (see
    /// ``MirrorPaths/mirroredExclusion(_:base:mirrorBase:anchor:outsideFolders:)``), and one that
    /// can have none stops the simulation.
    let exclusions: MirrorExclusions
    /// Whether the workspace lies under `/private`, as `/tmp` and `/var` do. SwiftLint reads a
    /// path there under two spellings, which changes what it does; see
    /// ``SimulationWorkspaceBuilder``.
    let isUnderPrivate: Bool

    /// The scope for mirroring the workspace at `workspaceRoot`, whose root config is
    /// `rootConfig` — the workspace's own, or the seed the mirror's root will get; either is
    /// read relative to the workspace, as it will be in the mirror.
    static func make(workspaceRoot: URL, rootConfig: URL?) throws -> Self {
        if isSymlink(workspaceRoot) {
            throw MirrorUnsupportedSetupError(
                reason: "The workspace is open at \(workspaceRoot.path), a symlink. SwiftLint linting a symlink "
                    + "finds files and configurations differently — with `excluded` set, none at all. Open "
                    + "\(workspaceRoot.resolvingSymlinksInPath().path) instead to simulate."
            )
        }
        let root = workspaceRoot.resolvingSymlinksInPath().standardizedFileURL
        let underPrivate = isUnderPrivate(workspaceRoot)
        if underPrivate, workspaceRoot.standardizedFileURL.path != root.path {
            throw MirrorUnsupportedSetupError(
                reason: "The workspace is open at \(workspaceRoot.path), through a symlink, under /private as /tmp "
                    + "and /var are. SwiftLint reads paths there two ways, and through the link which configurations "
                    + "it uses changes again. Open \(root.path) instead to simulate."
            )
        }
        var builder = MirrorScopeBuilder(root: root)
        // Its folder resolved like the root's, so what it pulls in compares with the root; the
        // file itself not, as a config that is a link still reads paths from where it is.
        if let resolvedConfig = rootConfig.map({
            $0.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent($0.lastPathComponent)
        }) {
            builder.configGraph.insert(resolvedConfig.resolvingSymlinksInPath().path)
            try builder.visit(resolvedConfig, base: root)
        }
        builder.merge()
        let placed = try builder.place()
        return Self(
            workspaceRoot: root.path,
            anchor: placed.anchor,
            lintRoot: placed.lintRoot,
            reach: builder.excludesAnything ? .everyLink : .towardIncluded(placed.included),
            walkRoots: placed.included.isEmpty ? nil : placed.included.filter { entry in
                !(entry.last ?? "").hasSuffix(".swift") && !isLink(entry, root: root)
            },
            includedFiles: placed.included.filter { ($0.last ?? "").hasSuffix(".swift") },
            hostedFolders: placed.hostedFolders,
            hostedLinks: placed.hostedLinks,
            referencedConfigs: placed.referencedConfigs,
            configGraph: builder.configGraph,
            exclusions: MirrorExclusions(patterns: builder.excludedPatterns),
            isUnderPrivate: underPrivate
        )
    }

    /// Whether the workspace folder itself is a symlink. (A link further up its path SwiftLint
    /// reads through as if it weren't there.)
    private static func isSymlink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.standardizedFileURL.path)) != nil
    }

    /// Whether the `included` entry `components` names a symlink, read literally.
    private static func isLink(_ components: [String], root: URL) -> Bool {
        guard !components.contains(where: MirrorLinkReach.hasGlob) else { return false }
        let path = components.reduce(root) { $0.appendingPathComponent($1) }.path
        return (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
    }

    /// Whether `url`'s real path starts with `/private/`. `resolvingSymlinksInPath()` drops
    /// that prefix, so this asks `realpath`.
    static func isUnderPrivate(_ url: URL) -> Bool {
        guard let resolved = realpath(url.path, nil) else { return url.path.hasPrefix("/private/") }
        defer { free(resolved) }
        return String(cString: resolved).hasPrefix("/private/")
    }
}
