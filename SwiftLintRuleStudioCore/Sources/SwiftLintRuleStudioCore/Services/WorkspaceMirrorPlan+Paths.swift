//
//  WorkspaceMirrorPlan+Paths.swift
//  SwiftLintRuleStudio
//
//  Walking a workspace for what its mirror holds, paths in the mirror's container, and the
//  configs SwiftLint finds above a folder.
//

import Foundation

nonisolated extension WorkspaceMirrorPlan {
    /// One of ``externalFolders``, and what its copy holds.
    struct OutsideCopy {
        let folder: ExternalFolder
        /// The real paths of the files and links there.
        let contents: () -> [String]
    }

    var outsideCopies: [OutsideCopy] {
        externalFolders.map { folder in
            OutsideCopy(folder: folder) {
                (sources.map(\.path) + links.map(\.path)).filter { $0.hasPrefix(folder.path + "/") }
                    .map { folder.original.path + $0.dropFirst(folder.path.count) }
            }
        }
    }

    /// The workspace's real path: the lint root's, below the folder the container stands for.
    var workspaceRoot: String {
        anchor == "/" ? "/" + lintRoot : anchor + "/" + lintRoot
    }

    /// Finds the links that decide what the mirror holds, and, where it took retracing
    /// SwiftLint's walk to tell that it ends, the files that walk finds.
    ///
    /// What the configs say settles most workspaces. It counts only on exclusions SwiftLint surely
    /// applies, so a loop it would refuse the walk decides (see ``SwiftLintFileWalk``): it is
    /// refused when the walk never ends, or that can't be told. An `included` entry through a link
    /// to a folder holding the workspace is walked too, as SwiftLint reads what lies past it at
    /// another path. And where the mirror would leave a looping link out, as one SwiftLint never
    /// gets to, the walk has the last word if it goes through that link. It also tells what the
    /// mirror must give when a link leads to a folder holding the workspace: SwiftLint then lints the
    /// workspace from outside it too.
    static func discover(
        _ scope: MirrorScope,
        outsideEntryLimit: Int,
        fileManager: FileManager
    ) throws -> (links: MirrorLinkDiscovery, retracedFiles: [String]?) {
        var refusal: MirrorUnsupportedSetupError?
        var settled: MirrorLinkDiscovery?
        do {
            let links = try findLinks(scope, outsideEntryLimit: outsideEntryLimit, fileManager: fileManager)
            if scope.reach != .everyLink { return (links, nil) }
            if scope.hosted.linksToHolders.isEmpty {
                let leadsToHolder = links.linkedFolders.contains { MirrorRegions.isInside(scope.workspaceRoot, $0) }
                if links.cyclicLinks.isEmpty, !leadsToHolder { return (links, nil) }
                settled = links
            }
        } catch let error as MirrorUnsupportedSetupError where scope.reach == .everyLink {
            refusal = error
        }
        switch try scope.walk.run(outsideEntryLimit: outsideEntryLimit) {
        case .neverEnds(let link):
            // The first link the configs don't keep SwiftLint out of may not be the one it is caught in.
            let endless = link.map(SwiftLintFileWalk.key)
            if endless != nil {
                _ = try findLinks(
                    scope,
                    outsideEntryLimit: outsideEntryLimit,
                    fileManager: fileManager,
                    endless: endless
                )
            }
            throw refusal ?? neverEnds(through: link, scope: scope)

        case .undecided(let doubt):
            if let settled { return (settled, nil) }
            throw undecided(doubt, link: refusal?.loopingLink)

        case .finds(let found):
            if let settled, !settled.cyclicLinks.contains(where: { link in
                found.followedLinks.contains(SwiftLintFileWalk.key(link))
            }) {
                return (settled, found.files)
            }
            let links = try findLinks(scope, found: found, limit: outsideEntryLimit, fileManager: fileManager)
            return (links, found.files)
        }
    }

    /// Finds the links as ``discover(_:outsideEntryLimit:fileManager:)`` does, once SwiftLint's walk is
    /// known to find `found`.
    private static func findLinks(
        _ scope: MirrorScope,
        found: SwiftLintFileWalk.Found,
        limit: Int,
        fileManager: FileManager
    ) throws -> MirrorLinkDiscovery {
        let links = try findLinks(
            scope,
            outsideEntryLimit: limit,
            fileManager: fileManager,
            followed: found.followedLinks
        )
        guard try needsLoopedHolders(links, toFind: found, scope: scope, limit: limit) else { return links }
        return try findLinks(
            scope,
            outsideEntryLimit: limit,
            fileManager: fileManager,
            followed: found.followedLinks,
            mirrorsLoopedHolders: true
        )
    }

    /// Whether SwiftLint lints other files for going through the looping links in `links` that lead to
    /// folders holding the workspace. Where it doesn't, the mirror does without them: such a folder may
    /// hold much that SwiftLint is kept out of, and configs that can't all have a place.
    private static func needsLoopedHolders(
        _ links: MirrorLinkDiscovery,
        toFind found: SwiftLintFileWalk.Found,
        scope: MirrorScope,
        limit: Int
    ) throws -> Bool {
        guard !links.loopsToHolders.isEmpty else { return false }
        let without = try scope.walk.run(outsideEntryLimit: limit, skipping: links.loopsToHolders)
        guard case .finds(let others) = without else { return true }
        return Set(others.files) != Set(found.files)
    }

    private static func neverEnds(through link: String?, scope: MirrorScope) -> MirrorUnsupportedSetupError {
        let which = link.map(SwiftLintFileWalk.key).map { path in
            let isInside = MirrorRegions.isInside(path, scope.workspaceRoot)
            return "the symlink at \(isInside ? relative(from: scope.workspaceRoot, to: path) : path)"
        }
        return MirrorUnsupportedSetupError(
            reason: "SwiftLint follows \(which ?? "a symlink") back into a folder that holds it, round and round "
                + "until it crashes. Remove the link."
        )
    }

    /// The refusal of a workspace SwiftLint may never get out of the symlink at `link` in, or of one
    /// an `included` entry leaves through a link when nil.
    private static func undecided(_ doubt: SwiftLintFileWalk.Doubt, link: String?) -> MirrorUnsupportedSetupError {
        let subject = link.map { "The symlink at \($0) leads back into a folder that holds it" }
            ?? "The configuration's `included` runs through a symlink to a folder that holds the workspace"
        let cause = switch doubt {
        case .configuration:
            "the configuration's `included`, `excluded`, `parent_config` or `child_config` holds an environment "
                + "variable that isn't set, or something other than text, or a file it pulls in isn't valid YAML, "
                + "which the simulation can't be sure to read as SwiftLint does"

        case .matching:
            "a path here holds an accented letter, an emoji or a character like them, which SwiftLint doesn't always "
                + "match whole against `excluded`, and which files that leaves can depend on its version"

        case .size:
            "the folders it leads to outside the workspace hold too many files to follow it through"
        }
        return MirrorUnsupportedSetupError(
            reason: "\(subject), and whether SwiftLint gets out can't be told: \(cause). To simulate, "
                + (link == nil ? "name the folder without the link." : "remove the link."),
            loopingLink: link
        )
    }

    /// Walks the workspace, and the folders beside it `included` entries reach, for its links.
    private static func findLinks(
        _ scope: MirrorScope,
        outsideEntryLimit: Int,
        fileManager: FileManager,
        followed: Set<String>? = nil,
        endless: String? = nil,
        mirrorsLoopedHolders: Bool = false
    ) throws -> MirrorLinkDiscovery {
        var discovery = MirrorLinkDiscovery(
            fileManager: fileManager,
            reach: scope.reach,
            workspaceRoot: scope.workspaceRoot,
            exclusions: scope.exclusions,
            walkRoots: scope.walkRoots,
            includedFiles: scope.includedFiles,
            isUnderPrivate: scope.isUnderPrivate,
            linksKnownFollowed: followed,
            endlessLink: endless,
            mirrorsLoopedHolders: mirrorsLoopedHolders,
            outsideEntryLimit: outsideEntryLimit
        )
        try discovery.explore(URL(fileURLWithPath: scope.workspaceRoot), at: "")
        // Each where SwiftLint sees it, relative to the workspace: `../Shared`, `../../Shared`.
        for folder in scope.hosted.folders {
            let url = URL(fileURLWithPath: folder)
            let place = MirrorRegions.besidePath(of: folder, in: scope) ?? url.lastPathComponent
            try discovery.explore(url, at: relative(from: scope.lintRoot, to: place))
        }
        for link in scope.hosted.links {
            let url = URL(fileURLWithPath: link)
            let place = MirrorRegions.besidePath(of: link, in: scope) ?? url.lastPathComponent
            try discovery.follow(linkAt: url, seenAt: relative(from: scope.lintRoot, to: place))
        }
        return discovery
    }

    /// Whether `config` is the one in the container itself.
    static func isAtTop(_ config: File) -> Bool { config.path == ConfigTreeDiscovery.configFileName }

    /// Whether a lookup can get out of the container without meeting a config that stops it — one the
    /// configuration doesn't already include.
    func canClimbPastContainer(_ regions: MirrorRegions, scope: MirrorScope) -> Bool {
        let atContainer = configs.first(where: Self.isAtTop)
        if let atContainer, !referencedConfigPaths.contains(atContainer.path) { return false }
        return looksAtTop(regions, scope: scope)
    }

    /// Whether SwiftLint, looking for some file's nested config, gets to the container itself: past each config
    /// placed so far, from beside the lint root or from the folder holding it.
    func looksAtTop(_ regions: MirrorRegions, scope: MirrorScope) -> Bool {
        let holder = scope.lintRoot.split(separator: "/").dropLast().joined(separator: "/")
        return (Self.placesBeside(regions, scope: scope) + (scope.looksAboveWorkspace ? [holder] : []))
            .contains { !stopsLookup(from: $0) }
    }

    /// The folders beside or around the lint root SwiftLint looks for configs from, relative to the
    /// container; "" for the container itself.
    static func placesBeside(_ regions: MirrorRegions, scope: MirrorScope) -> [String] {
        regions.beside.map(\.mirror) + regions.fileRegions.filter(\.isBeside).map(\.region.mirror)
            + scope.hosted.configFolders.map { MirrorRegions.placeInContainer(of: $0, in: scope) ?? "" }
    }

    /// Whether SwiftLint, looking for a config from `folder` up, meets one below the container. It
    /// passes over those the configuration pulls in.
    func stopsLookup(from folder: String) -> Bool {
        var components = folder.split(separator: "/")
        while !components.isEmpty {
            let config = components.joined(separator: "/") + "/" + ConfigTreeDiscovery.configFileName
            if !referencedConfigPaths.contains(config), configs.contains(where: { $0.path == config }) { return true }
            components.removeLast()
        }
        return false
    }

    /// The folder in the outside folder holding the copy at `mirror` (`…/<n>/tree`).
    static func outsideFolder(of mirror: String) -> String {
        mirror.hasSuffix("/tree") ? String(mirror.dropLast("/tree".count)) : mirror
    }

    /// What a link in the folder `from` to `target` points at, both relative to the mirror's
    /// container: `target` relative to the folder, or `.` for the folder itself.
    static func linkDestination(from folder: String, to target: String) -> String {
        let destination = relative(from: folder, to: target)
        return destination.isEmpty ? "." : destination
    }

    /// `target` relative to the folder `from`, both relative to the mirror's container.
    static func relative(from folder: String, to target: String) -> String {
        let folderComponents = folder.split(separator: "/")
        let targetComponents = target.split(separator: "/")
        let shared = zip(folderComponents, targetComponents).prefix { $0 == $1 }.count
        let ups = Array(repeating: "..", count: folderComponents.count - shared)
        return (ups + targetComponents.dropFirst(shared).map(String.init)).joined(separator: "/")
    }

    /// The `.swiftlint.yml` in `folder` or the nearest folder above it, up to `/`, passing over
    /// those at the paths in `skipping`, as SwiftLint passes over the configs that make up the
    /// configuration — but not over one a link leads to one of them from.
    static func nearestConfig(from folder: URL, fileManager: FileManager, skipping: Set<String> = []) -> URL? {
        var current = folder
        while true {
            let candidate = current.appendingPathComponent(ConfigTreeDiscovery.configFileName)
            if fileManager.fileExists(atPath: candidate.path),
               !skipping.contains(candidate.path) {
                return candidate
            }
            guard current.path != "/" else { return nil }
            current = current.deletingLastPathComponent()
        }
    }

    /// Mirrors, at their own places, the configs from `folder` up to the anchor, exclusive —
    /// those SwiftLint may find above a folder beside the workspace.
    mutating func placeConfigsBetween(_ folder: URL, scope: MirrorScope, fileManager: FileManager) {
        var current = folder
        while let mirror = MirrorRegions.placeInContainer(of: current.path, in: scope) {
            let config = current.appendingPathComponent(ConfigTreeDiscovery.configFileName)
            if fileManager.fileExists(atPath: config.path), !scope.configGraph.contains(config.path) {
                configs.append(File(source: config, path: mirror + "/" + ConfigTreeDiscovery.configFileName))
            }
            current = current.deletingLastPathComponent()
        }
    }
}
