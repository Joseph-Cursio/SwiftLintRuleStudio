//
//  WorkspaceMirrorPlan.swift
//  SwiftLintRuleStudio
//
//  What a rule simulation's mirror of a workspace holds, symlinks included.
//

import Foundation

/// What a simulation mirror holds: the `.swift` files to hardlink, the `.swiftlint.yml` files
/// to rewrite, and the symlinks to recreate.
///
/// The mirror must make SwiftLint lint exactly the files it lints in the real workspace, and
/// how SwiftLint treats a symlink depends on the configuration in ways no short rule captures.
/// With no `excluded`, it lists files with `subpaths(atPath:)`, which follows an `included`
/// entry that is a link but no link inside one. With `excluded`, it resolves every link it
/// meets, reports the files behind it at their real paths (so an exclusion written under the
/// link's path never reaches them), and drops a file it reaches twice; yet an `included` entry
/// that is itself a link yields nothing. Globs, `**` above all, expand differently again. The
/// mirror once turned followed links into real folders, and each of those broke in turn.
///
/// So the mirror keeps links as links, and lets SwiftLint decide. A link to a folder in the
/// workspace points at that folder's mirror. A link to a folder outside the workspace points at
/// a mirror of that folder outside the lint root, as the real one is outside the workspace, so
/// SwiftLint reaches it only through the link; the configs in it are rewritten like any other.
/// One in the folder holding the workspace keeps its own place beside the lint root — the
/// container stands for that folder — with the configs between it and the container, so `../`
/// paths and config lookups mean the same in the mirror. One that itself holds the workspace is
/// mirrored around the lint root, in a container that stands for a folder further up, so the
/// workspace is there once. One further out than the container's folder goes in the container's
/// outside folder, beside the nearest config above it, or an empty one when it has none. A link to
/// a file outside the workspace points at a copy of just that file, placed the same way.
/// ``MirrorLinkReach`` keeps the walk to the links SwiftLint can follow; ``MirrorRegions`` decides
/// the places.
///
/// Where it can't be exact the plan leans toward including: a file missing from the mirror
/// measures 0, which reads as "safe to enable", while an extra one only over-counts. Where it
/// can't reproduce a setup at all it refuses (``MirrorUnsupportedSetupError``), so the
/// simulation fails rather than guess. Left out on purpose: links that close a cycle. SwiftLint
/// walking one with `excluded` set follows it until it crashes — in-process, the app — so where
/// it would, and nothing excludes it, the plan refuses the workspace instead.
nonisolated struct WorkspaceMirrorPlan: Sendable {
    /// A real file and its place in the mirror.
    struct File: Equatable, Sendable {
        let source: URL
        /// Relative to the mirror's container, which holds the lint root at ``lintRoot``.
        let path: String
    }

    /// A symlink to recreate.
    struct Link: Equatable, Sendable {
        /// Relative to the mirror's container.
        let path: String
        /// Relative to the link's folder, so it survives the container being moved.
        let destination: String
    }

    /// A folder outside the workspace that links point into, and where its mirror is.
    struct ExternalFolder: Equatable, Sendable {
        let original: URL
        /// Relative to the mirror's container.
        let path: String
    }

    /// The folder the mirror's container stands for; see ``MirrorScope/anchor``.
    private(set) var anchor = ""
    /// See ``MirrorScope/excludedPatterns``.
    private(set) var excludedPatterns: Set<String> = []
    /// See ``MirrorScopeBuilder/readings``.
    private(set) var readings = MirrorEntryReadings()
    /// The folder that holds the mirror's container, once there is one.
    var containersFolder = ""
    /// The lint root's path in the mirror's container: the workspace folder's own name.
    private(set) var lintRoot = ""
    private(set) var sources: [File] = []
    var configs: [File] = []
    var links: [Link] = []
    /// Folders outside the workspace mirrored in the container — beside the lint root or in its
    /// outside folder — so a path SwiftLint reports in one can be put back at the real one.
    private(set) var externalFolders: [ExternalFolder] = []
    /// Every folder a link points at, so a link to a folder with nothing to mirror still resolves.
    var linkedFolderPaths: [String] = []
    /// Where the configs the root config pulls in are, relative to the container.
    var referencedConfigPaths: Set<String> = []
    /// The real paths of those whose copy has another name; see ``settlePulledInConfigs(_:outsideEntryLimit:)``.
    var renamedConfigs: Set<String> = []
    /// Those that SwiftLint applies once more to some files and maybe not to others, and that turn rules off. For one
    /// of those rules, the simulation stops.
    var partlyAppliedConfigs: Set<String> = []
    /// Where the root config is again, relative to the container: SwiftLint meets it at another path, through
    /// a link or as the file the root config is a link to, and there takes it for a nested config.
    var repeatedConfigPaths: Set<String> = []
    /// Where a config with nothing in it goes, relative to the container: above each copy in the outside
    /// folder that has none (see ``stopLookups(from:)``), and in the container itself, outside `/private`, where
    /// SwiftLint would go on past it.
    private(set) var emptyConfigPaths: [String] = []
    /// Whether SwiftLint, looking for some file's nested config, may climb out of the mirror's
    /// container — and so find a config above it that nothing in the workspace sees.
    private(set) var climbsPastContainer = false
    /// The files SwiftLint lints in the workspace, by ``SwiftLintFileWalk``, when it took that to
    /// tell that a link isn't followed for ever, or the mirror has a ``missingLink``, or a pattern in `excluded`
    /// is for paths the mirror has none of; else nil. The mirror is checked against them.
    var retracedFiles: [String]?
    /// The files SwiftLint lints in the workspace, by the paths it has for them, where it took those to tell what it
    /// makes of files in `/tmp`, `/var` or `/etc`, or of a config the root one pulls in; else nil.
    var lintedFiles: [String]?
    /// See ``findRepeatedFiles(_:outsideEntryLimit:)``.
    var repeatedFiles = MirrorPathMapping.RepeatedFiles()
    /// A link SwiftLint may go through that the mirror leaves out, having nowhere to point it: it
    /// leads to a folder holding the workspace.
    var missingLink: MirrorHosted.FolderLink?
    /// Whether the ``missingLink`` is on the way to what an `included` entry names, as far as the
    /// entries tell; else it only might be, through other links.
    var isMissingLinkOnTheWay = false

    private var placedSourcePaths: Set<String> = []
    private var outsideEntries = 0
    private var outsideEntryLimit = MirrorLinkDiscovery.outsideEntryLimit

    /// The plan for mirroring the workspace `configured` describes, in a container that stands for a
    /// folder further up when links lead there (see ``MirrorScope/withPlaces(for:)``).
    ///
    /// Synchronous and slow on a large tree, so call it off the main actor. It stops with
    /// `CancellationError` when the task running it is cancelled, with ``MirrorTooLargeError``
    /// when it would copy more from outside the workspace than the limit, and with
    /// ``MirrorUnsupportedSetupError`` when it can't reproduce the workspace's configs.
    static func make(
        for configured: MirrorScope,
        outsideEntryLimit: Int = MirrorLinkDiscovery.outsideEntryLimit,
        fileManager: FileManager = .default
    ) throws -> Self {
        let (discovery, retraced) = try discover(
            configured,
            outsideEntryLimit: outsideEntryLimit,
            fileManager: fileManager
        )
        let scope = try configured.withPlaces(for: discovery.linkedFolders)
        func layOut(retraced: [String]?, linkedFilesApart: Bool) throws -> Self {
            let regions = MirrorRegions(
                scope: scope,
                linkedFolders: discovery.linkedFolders,
                linkedFiles: discovery.linkedFiles.union(scope.hosted.files),
                linkedFilesApart: linkedFilesApart
            )
            var plan = Self()
            plan.retracedFiles = retraced
            plan.outsideEntryLimit = outsideEntryLimit
            try plan.fill(scope, regions: regions, discovery: discovery)
            return plan
        }
        let filesAbove = discovery.linkedFilesAboveWorkspace(upTo: scope.anchor)
        do {
            return try layOut(retraced: retraced, linkedFilesApart: false)
        } catch let refusal as MirrorUnsupportedSetupError where !filesAbove.isEmpty {
            // At its own place such a file needs the config SwiftLint finds above it at the container,
            // where the configuration may already have another. Apart it has its own beside it, but
            // `excluded` may miss it there, or take it: the mirror is checked against what SwiftLint
            // lints in the workspace.
            switch try scope.walk.run(outsideEntryLimit: outsideEntryLimit) {
            case .finds(let found):
                return try layOut(retraced: found.files, linkedFilesApart: true)

            case .undecided where !filesAbove.contains(where: scope.exclusions.excludes):
                // Nothing to check it against, but no entry that can be read names such a file.
                return try layOut(retraced: retraced, linkedFilesApart: true)

            case .undecided, .neverEnds:
                throw refusal
            }
        }
    }

    /// Places everything in the empty plan.
    private mutating func fill(
        _ scope: MirrorScope,
        regions: MirrorRegions,
        discovery: MirrorLinkDiscovery
    ) throws {
        let fileManager = discovery.fileManager
        anchor = scope.anchor
        excludedPatterns = scope.excludedPatterns
        readings = scope.readings
        lintRoot = scope.lintRoot
        configs = scope.referencedConfigs
        referencedConfigPaths = Set(scope.referencedConfigs.map(\.path))
        try placeConfigsAbove(regions, scope: scope, fileManager: fileManager)
        for fileRegion in regions.fileRegions {
            let original = URL(fileURLWithPath: fileRegion.region.real)
            externalFolders.append(ExternalFolder(original: original, path: fileRegion.region.mirror))
            placeFiles(of: fileRegion, skipping: scope.configGraph, fileManager: fileManager)
        }
        try place(
            URL(fileURLWithPath: regions.workspace.real),
            at: regions.workspace.mirror,
            regions: regions,
            discovery: discovery,
            counted: false
        )
        for region in regions.beside + regions.externals {
            try place(URL(fileURLWithPath: region.real), at: region.mirror, regions: regions, discovery: discovery)
        }
        try placeHostedLinks(scope, regions: regions)
        try retraceMissingLink(scope, outsideEntryLimit: outsideEntryLimit)
        try retracePrivatePatterns(scope, outsideEntryLimit: outsideEntryLimit)
        try findRepeatedFiles(scope, regions: regions, outsideEntryLimit: outsideEntryLimit)
        try settlePulledInConfigs(scope, outsideEntryLimit: outsideEntryLimit)
        stopLookups(from: regions)
        climbsPastContainer = canClimbPastContainer(regions, scope: scope)
        if climbsPastContainer, !scope.isUnderPrivate, !scope.referencedConfigs.contains(where: Self.isAtTop) {
            // No config is above the workspace, or one would be here.
            emptyConfigPaths.append(ConfigTreeDiscovery.configFileName)
            climbsPastContainer = false
        }
        var seen: Set<String> = []
        configs = configs.filter { seen.insert($0.path).inserted }.sorted { $0.path < $1.path }
        settleRootConfiguration()
    }

    /// Mirrors the configs SwiftLint finds above the folders the mirror copies from outside the
    /// workspace. It looks for a file's nested config from its real folder up to `/`, passing over
    /// the configs that make up the configuration, so:
    /// - beside each folder in the outside folder, the nearest config above it;
    /// - for folders at their own places beside the lint root, the configs between them and the
    ///   workspace's folder, at their own places too, and at the container — which stands for
    ///   that folder — the nearest config at or above it, unless one of those keeps SwiftLint from it.
    ///
    /// A workspace SwiftLint climbs out of for the files in it as well gets that last one too (see
    /// ``MirrorScope/looksAboveWorkspace``): it climbs out of the mirror's lint root the same way.
    private mutating func placeConfigsAbove(
        _ regions: MirrorRegions,
        scope: MirrorScope,
        fileManager: FileManager
    ) throws {
        let graph = scope.configGraph
        for external in regions.externals {
            let original = URL(fileURLWithPath: external.real)
            externalFolders.append(ExternalFolder(original: original, path: external.mirror))
            let folder = original.deletingLastPathComponent()
            if let above = Self.nearestConfig(from: folder, fileManager: fileManager, skipping: graph) {
                let path = Self.outsideFolder(of: external.mirror) + "/" + ConfigTreeDiscovery.configFileName
                configs.append(File(source: above, path: path))
            }
        }
        for beside in regions.beside {
            let original = URL(fileURLWithPath: beside.real)
            externalFolders.append(ExternalFolder(original: original, path: beside.mirror))
            placeConfigsBetween(original.deletingLastPathComponent(), scope: scope, fileManager: fileManager)
        }
        let besideFiles = regions.fileRegions.filter(\.isBeside)
        for fileRegion in besideFiles {
            placeConfigsBetween(URL(fileURLWithPath: fileRegion.region.real), scope: scope, fileManager: fileManager)
        }
        for folder in scope.hosted.configFolders {
            placeConfigsBetween(URL(fileURLWithPath: folder), scope: scope, fileManager: fileManager)
        }
        if scope.looksAboveWorkspace {
            // The files in the workspace climb out of it too, through the folders up to the anchor.
            let workspaceParent = URL(fileURLWithPath: scope.workspaceRoot).deletingLastPathComponent()
            placeConfigsBetween(workspaceParent, scope: scope, fileManager: fileManager)
        }
        let anchorURL = URL(fileURLWithPath: scope.anchor)
        guard looksAtTop(regions, scope: scope),
              let above = Self.nearestConfig(from: anchorURL, fileManager: fileManager, skipping: graph)
        else { return }
        if let referenced = configs.first(where: Self.isAtTop) {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration pulls in \(referenced.source.path), and SwiftLint also applies "
                    + "\(above.path) to files \(scope.looksAboveWorkspace ? "in" : "beside") the workspace; one "
                    + "copy can't hold both."
            )
        }
        configs.append(File(source: above, path: ConfigTreeDiscovery.configFileName))
    }

    /// Puts an empty config above each copy in the outside folder that has none above it.
    ///
    /// Those copies sit in the container, so SwiftLint looking up from one would go on to the config
    /// there, which isn't above the real folder. It would apply it even when the configuration already
    /// includes it: SwiftLint knows those configs by path, and under `/private` it reads a file behind a
    /// link to a folder without that prefix, and the configs with it. An empty config ends the lookup and
    /// changes no rule, so the file gets the workspace's configuration, as the real one does.
    private mutating func stopLookups(from regions: MirrorRegions) {
        let copies = regions.externals.map(\.mirror)
            + regions.fileRegions.filter { !$0.isBeside }.map(\.region.mirror)
        emptyConfigPaths = copies.filter { !stopsLookup(from: $0) }.map {
            Self.outsideFolder(of: $0) + "/" + ConfigTreeDiscovery.configFileName
        }
    }

    // MARK: - Placing

    /// Places `folder`'s entries at `mirrorPath`. Entries of a folder outside the workspace
    /// are `counted` against the limit: they are what the mirror copies on the workspace's
    /// behalf. The workspace in such a folder is placed on its own, not again with it.
    private mutating func place(
        _ folder: URL,
        at mirrorPath: String,
        regions: MirrorRegions,
        discovery: MirrorLinkDiscovery,
        counted: Bool = true
    ) throws {
        try Task.checkCancellation()
        let entries = MirrorDirectoryEntry.list(folder, fileManager: discovery.fileManager)
        if counted {
            outsideEntries += entries.count
            if outsideEntries > outsideEntryLimit {
                throw MirrorTooLargeError(limit: outsideEntryLimit, link: nil, target: folder.path)
            }
        }
        for entry in entries {
            let entryMirrorPath = mirrorPath + "/" + entry.name
            switch entry.kind {
            case .folder:
                guard entry.url.path != regions.workspace.real else { continue }
                try place(entry.url, at: entryMirrorPath, regions: regions, discovery: discovery, counted: counted)

            case .file:
                record(entry.url, at: entryMirrorPath)

            case .folderLink(let target):
                placeFolderLink(
                    MirrorHosted.FolderLink(path: entry.url.path, target: target.path),
                    at: entryMirrorPath,
                    in: mirrorPath,
                    regions: regions,
                    discovery: discovery
                )

            case .fileLink(let target):
                placeFileLink(entry, target: target, at: entryMirrorPath, in: mirrorPath, regions: regions)
            }
        }
    }

    private mutating func placeFileLink(
        _ entry: MirrorDirectoryEntry,
        target: URL,
        at entryMirrorPath: String,
        in folderMirrorPath: String,
        regions: MirrorRegions
    ) {
        // SwiftLint reads a nested config through a link, whatever it excludes.
        if entry.name == ConfigTreeDiscovery.configFileName {
            configs.append(File(source: entry.url, path: entryMirrorPath))
            return
        }
        guard entry.mayBeLinted(asLinkTo: target) else { return }
        guard let targetMirrorPath = regions.mirrorPath(of: target.path) else {
            sources.append(File(source: target, path: entryMirrorPath))
            return
        }
        if !regions.isMirrored(file: target.path), placedSourcePaths.insert(targetMirrorPath).inserted {
            // Not a `.swift` file, so not mirrored of itself. SwiftLint lints it by the link's name when
            // it lints the link, and skips it when it resolves the link first, as with `excluded`.
            sources.append(File(source: target, path: targetMirrorPath))
        }
        let destination = Self.linkDestination(from: folderMirrorPath, to: targetMirrorPath)
        links.append(Link(path: entryMirrorPath, destination: destination))
    }

    private mutating func placeFiles(
        of fileRegion: MirrorRegions.FileRegion,
        skipping graph: Set<String>,
        fileManager: FileManager
    ) {
        let folder = URL(fileURLWithPath: fileRegion.region.real)
        for file in fileRegion.files {
            let url = URL(fileURLWithPath: file)
            // One an `included` entry names may be a link: SwiftLint lints it where the link is.
            sources.append(File(source: url.resolvingSymlinksInPath(), path: fileRegion.mirrorPath(of: file)))
        }
        guard !fileRegion.isBeside else { return }
        if let config = Self.nearestConfig(from: folder, fileManager: fileManager, skipping: graph) {
            let path = fileRegion.region.mirror + "/" + ConfigTreeDiscovery.configFileName
            configs.append(File(source: config, path: path))
        }
    }

    private mutating func record(_ file: URL, at mirrorPath: String) {
        if file.pathExtension == "swift" {
            guard placedSourcePaths.insert(mirrorPath).inserted else { return }
            sources.append(File(source: file, path: mirrorPath))
        } else if file.lastPathComponent == ConfigTreeDiscovery.configFileName {
            configs.append(File(source: file, path: mirrorPath))
        }
    }
}
