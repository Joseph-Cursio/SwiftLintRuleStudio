//
//  MirrorScope.swift
//  SwiftLintRuleStudio
//
//  What a simulation mirror must reach beyond the workspace, from the configs that decide it —
//  or why it can't.
//

import Foundation
import SwiftLintCLISeam

/// What the mirror must hold beyond the workspace, worked out from the root config and the
/// configs it pulls in.
///
/// The mirror's container stands for a folder holding the workspace — its anchor: the
/// workspace's parent, or the ancestor as far up as a config climbs, up to
/// ``maximumClimb`` levels, or above a folder holding the workspace that a link leads to
/// (``withPlaces(for:)``) or that an exclusion takes or matches anything in, as that would match the
/// container's outside folder too. The lint root is the path from the anchor down to the workspace,
/// by the folders' own names, so a path climbing out of the workspace — `included:
/// [../Shared]`, `parent_config: ../../.swiftlint.yml` — lands in the container just as it lands
/// beside the real workspace. An absolute path is written that way in the mirror. Anything it can't
/// place (a path climbing further, a remote config) is refused with ``MirrorUnsupportedSetupError``, and a
/// configuration SwiftLint drops for its defaults with ``RejectedConfigurationError``.
nonisolated struct MirrorScope: Sendable {
    /// Where the mirrors of folders outside the workspace that links point into are kept, in
    /// the container. Not a name a workspace's neighbour is likely to have.
    static let outsideFolderName = ".swiftlint-rule-studio-outside"
    /// The folder in that one for what the mirror doesn't hold; it is never made. The others there have
    /// numbers for names.
    static let absentFolderName = "absent"
    /// An `excluded` entry that matches nothing.
    static let absentExclusion = outsideFolderName + "/" + absentFolderName + "/excluded"
    /// An `included` entry that leads nowhere, and that no exclusion names.
    static let absentInclusion = outsideFolderName + "/" + absentFolderName + "/included"
    /// A name for a container, which gets another for each rule.
    static func newContainerName() -> String { UUID().uuidString }
    /// The `excluded` pattern for any container in the folder that holds them: as many characters as each
    /// one's name has.
    static let containerPattern = String(repeating: "?", count: newContainerName().count)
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
    /// workspace, by their own names as stored (see ``StoredSpelling``), so an entry that climbs out
    /// and back in by name (`../App/Sources`) still resolves.
    let lintRoot: String
    /// The config this was made from; see ``make(workspaceRoot:rootConfig:mutualReferences:below:)``.
    let rootConfig: URL?
    let mutualReferences: MutualReferences
    let reach: MirrorLinkReach
    /// Where SwiftLint starts its walks when it follows every link: each `included` entry, as
    /// ``MirrorLinkReach/towardIncluded(_:)`` holds them, that names folders and isn't itself a
    /// link — a `.swift` pattern it lints without walking, and from a link it walks nothing — or,
    /// with no `included`, the whole workspace (nil).
    let walkRoots: [[String]]?
    /// The `included` entries naming `.swift` files, as ``walkRoots`` holds the rest: SwiftLint
    /// lints them without walking, so it goes through a link on the way to one just once.
    let includedFiles: [[String]]
    /// What beside the workspace the mirror must hold for the `included` entries.
    let hosted: MirrorHosted
    /// The walk SwiftLint makes with these configs, retraced where they don't settle whether it
    /// ends; see ``WorkspaceMirrorPlan/discover(_:outsideEntryLimit:fileManager:)``.
    let walk: SwiftLintFileWalk
    /// The configs the root config pulls in through `parent_config` or `child_config`, where
    /// SwiftLint will look for them; paths relative to the container.
    let referencedConfigs: [WorkspaceMirrorPlan.File]
    /// The root config and the configs it pulls in, by the paths SwiftLint reads them at: a link
    /// among them, or on the way to one, isn't resolved. SwiftLint looking for a file's nested
    /// config passes over these paths, as they already make up the configuration, but not over
    /// another that leads to one of the files.
    let configGraph: Set<String>
    /// What the root config and the configs it pulls in exclude. SwiftLint applies it in the
    /// mirror too: the mirror writes each entry to name its place there (see
    /// ``MirrorPaths/mirroredExclusion(_:base:anchor:outsideFolders:)``), and one that
    /// can have none stops the simulation.
    let exclusions: MirrorExclusions
    /// The patterns ``exclusions`` are made from: absolute, and only those the merged configuration keeps.
    let excludedPatterns: Set<String>
    /// See ``MirrorScopeBuilder/readings``.
    let readings: MirrorEntryReadings
    /// Whether the workspace lies under `/private`, as `/tmp` and `/var` do. SwiftLint reads a
    /// path there under two spellings, which changes what it does; see
    /// ``SimulationWorkspaceBuilder``.
    let isUnderPrivate: Bool
    /// Whether the configuration excludes something, and a folder's name on the way to the workspace, or its
    /// own, isn't stored as a `URL` spells it (see ``StoredSpelling``).
    let isSpelledApart: Bool

    /// Whether SwiftLint, looking for the nested config of a file in the workspace, goes on past the
    /// workspace's folder.
    var looksAboveWorkspace: Bool { isUnderPrivate || isSpelledApart }

    /// The scope for mirroring the workspace at `workspaceRoot`, whose root config is
    /// `rootConfig` — the workspace's own, or the seed the mirror's root will get; either is
    /// read relative to the workspace, as it will be in the mirror.
    ///
    /// With `holder`, a folder holding the workspace, the container stands for one above it, so
    /// that `holder` has a place there. `mutualReferences` is what the backend has.
    static func make(
        workspaceRoot: URL,
        rootConfig: URL?,
        mutualReferences: MutualReferences = .usedOnSomeRuns,
        below holder: String? = nil
    ) throws -> Self {
        let root = workspaceRoot.resolvingSymlinksInPath().standardizedFileURL
        let underPrivate = isUnderPrivate(workspaceRoot)
        try checkOpenedPath(of: workspaceRoot, root: root, isUnderPrivate: underPrivate)
        let (builder, fileWalk) = try read(
            rootConfig,
            root: root,
            workspaceRoot: workspaceRoot,
            mutualReferences: mutualReferences
        )
        // Refused also where SwiftLint finds the root config again as a nested one, under /private or through a
        // link to it in a subfolder. Its own lists do apply there, but not the configs it pulls in.
        if let rejection = builder.references?.rejection {
            throw RejectedConfigurationError(rejection: rejection, workspaceRoot: root.path)
        }
        let stored = StoredSpelling.realPath(of: workspaceRoot) ?? root.path
        let isApart = builder.excludesAnything && StoredSpelling.differsFromURL(stored)
        // With nothing excluded SwiftLint compares no paths, so their names don't matter.
        let placed = try builder.place(
            below: holder,
            climbing: builder.excludesAnything ? StoredSpelling.climb(aboveNamesOf: stored) : 1,
            pastReferenced: isApart
        )
        let storedNames = stored.split(separator: "/").suffix(placed.lintRoot.split(separator: "/").count)
        return Self(
            workspaceRoot: root.path,
            anchor: placed.anchor,
            lintRoot: storedNames.joined(separator: "/"),
            rootConfig: rootConfig,
            mutualReferences: mutualReferences,
            reach: builder.excludesAnything
                ? .everyLink
                : .towardIncluded(MirrorEntryIndex(placed.included.entries + placed.included.rewritten)),
            walkRoots: !builder.includesAnything ? nil : placed.included.entries.filter { entry in
                !(entry.last ?? "").hasSuffix(".swift") && !isLink(entry, root: root)
            },
            includedFiles: placed.included.entries.filter { ($0.last ?? "").hasSuffix(".swift") },
            hosted: placed.included.hosted,
            walk: fileWalk,
            referencedConfigs: placed.referencedConfigs,
            configGraph: builder.configGraph,
            exclusions: MirrorExclusions(patterns: builder.excludedPatterns),
            excludedPatterns: Set(builder.excludedPatterns),
            readings: builder.readings,
            isUnderPrivate: underPrivate,
            isSpelledApart: isApart
        )
    }

    /// Refuses a workspace that was opened through a symlink SwiftLint reads another way. `root` is its real path.
    private static func checkOpenedPath(of workspaceRoot: URL, root: URL, isUnderPrivate: Bool) throws {
        if isSymlink(workspaceRoot) {
            throw MirrorUnsupportedSetupError(
                reason: "The workspace is open at \(workspaceRoot.path), a symlink. SwiftLint linting a symlink "
                    + "finds files and configurations differently — with `excluded` set, none at all. Open "
                    + "\(workspaceRoot.resolvingSymlinksInPath().path) instead to simulate."
            )
        }
        if isUnderPrivate, workspaceRoot.standardizedFileURL.path != root.path {
            throw MirrorUnsupportedSetupError(
                reason: "The workspace is open at \(workspaceRoot.path), through a symlink, under /private as /tmp "
                    + "and /var are. SwiftLint reads paths there two ways, and through the link which configurations "
                    + "it uses changes again. Open \(root.path) instead to simulate."
            )
        }
    }

    /// The walk SwiftLint makes in the mirror at `root`, whose root config is `rootConfig`. Nothing is placed for
    /// another copy: the mirror's own exclusions may start above it (see ``containerPattern``).
    static func walk(ofMirrorAt root: URL, rootConfig: URL) throws -> SwiftLintFileWalk {
        let resolved = root.resolvingSymlinksInPath().standardizedFileURL
        return try read(rootConfig, root: resolved, workspaceRoot: root).walk
    }

    /// `rootConfig` and the configs it pulls in, read and merged, and the walk SwiftLint makes with them, for
    /// the workspace opened at `workspaceRoot`, whose real path is `root`.
    private static func read(
        _ rootConfig: URL?,
        root: URL,
        workspaceRoot: URL,
        mutualReferences: MutualReferences = .usedOnSomeRuns
    ) throws -> (builder: MirrorScopeBuilder, walk: SwiftLintFileWalk) {
        var builder = MirrorScopeBuilder(root: root, workingDirectory: workspaceRoot)
        // Its folder resolved like the root's, so what it pulls in compares with the root; the
        // file itself not, as a config that is a link still reads paths from where it is.
        if let resolvedConfig = rootConfig.map({
            $0.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent($0.lastPathComponent)
        }) {
            builder.configGraph.insert(resolvedConfig.standardizedFileURL.path)
            builder.references = ConfigReferenceGraph(
                root: resolvedConfig.path,
                workspace: root.path,
                hasPrivatePrefix: isUnderPrivate(workspaceRoot) && mutualReferences == .usedOnSomeRuns,
                mutualReferences: mutualReferences
            )
            try builder.visit(resolvedConfig, base: root)
        }
        let fileWalk = SwiftLintFileWalk(
            workspace: workspaceRoot,
            configs: builder.writtenConfigs,
            isComplete: builder.readsAllConfigs
        )
        builder.merge(as: fileWalk)
        return (builder, fileWalk)
    }

    /// This scope, or where links lead to folders in `linkedFolders` that hold the workspace, one
    /// whose container stands for a folder above them all, and so has a place for each.
    ///
    /// A folder like that must be there just once, with the workspace in it: beside a second copy
    /// SwiftLint would lint the workspace twice, and there it wouldn't be where `excluded` says.
    /// The container can't stand for the folder itself, as it holds more than that folder does:
    /// the copies of those further out.
    func withPlaces(for linkedFolders: Set<String>) throws -> Self {
        let holders = linkedFolders.filter { $0 != workspaceRoot && MirrorRegions.isInside(workspaceRoot, $0) }
        guard let outermost = holders.min(by: { $0.count < $1.count }),
              MirrorRegions.placeInContainer(of: outermost, in: self) == nil else { return self }
        return try .make(
            workspaceRoot: walk.workspace,
            rootConfig: rootConfig,
            mutualReferences: mutualReferences,
            below: outermost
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
        let path = components.reduce(root) { $0.appendingPathComponent($1) }.standardizedFileURL.path
        guard (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil else { return false }
        // SwiftLint does list `/tmp`, `/var` and `/etc`, which lead to `/private`.
        return URL(fileURLWithPath: path).resolvingSymlinksInPath().path != path
    }

    /// Whether `url`'s real path starts with `/private/`. `resolvingSymlinksInPath()` drops
    /// that prefix, so this asks `realpath`.
    static func isUnderPrivate(_ url: URL) -> Bool {
        (StoredSpelling.realPath(of: url) ?? url.path).hasPrefix("/private/")
    }
}
