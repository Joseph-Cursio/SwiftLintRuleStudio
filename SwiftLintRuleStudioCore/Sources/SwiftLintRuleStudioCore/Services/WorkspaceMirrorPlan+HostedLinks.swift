//
//  WorkspaceMirrorPlan+HostedLinks.swift
//  SwiftLintRuleStudio
//
//  Recreating links to folders, those on the way to what `included` names among them, and finding out
//  whether one the mirror can't hold matters.
//

import Foundation

nonisolated extension WorkspaceMirrorPlan {
    /// Recreates `link`, in a mirrored folder, at `mirrorPath` in the folder `folderMirrorPath`, or
    /// leaves it out where SwiftLint can't follow it.
    mutating func placeFolderLink(
        _ link: MirrorHosted.FolderLink,
        at mirrorPath: String,
        in folderMirrorPath: String,
        regions: MirrorRegions,
        discovery: MirrorLinkDiscovery
    ) {
        // A link SwiftLint can't follow, into a folder outside every mirrored one, has
        // nowhere to point; it isn't linted in the workspace either. A link back into a
        // folder holding it is a cycle, whether or not the walk got that far — unless
        // SwiftLint goes through it all the same (see ``MirrorLinkDiscovery/linksOnTheWay``).
        let isOnTheWay = discovery.linksOnTheWay.contains(link.path)
        guard isOnTheWay || (!discovery.cyclicLinks.contains(link.path)
            && !MirrorRegions.isInside(link.path, link.target)) else {
            if missingLink == nil, discovery.reach != .everyLink {
                missingLink = link
            }
            return
        }
        guard let targetMirrorPath = regions.mirrorPath(of: link.target) else {
            if isOnTheWay, !isMissingLinkOnTheWay {
                isMissingLinkOnTheWay = true
                missingLink = link
            }
            return
        }
        let destination = Self.linkDestination(from: folderMirrorPath, to: targetMirrorPath)
        links.append(Link(path: mirrorPath, destination: destination))
        linkedFolderPaths.append(targetMirrorPath)
    }

    /// With a ``missingLink``, finds what SwiftLint lints in the workspace, to check the mirror
    /// against: a pattern in `included` may match the link and find nothing past it, or files.
    mutating func retraceMissingLink(_ scope: MirrorScope, outsideEntryLimit limit: Int) throws {
        guard let missingLink, retracedFiles == nil else { return }
        guard case .finds(let found) = try scope.walk.run(outsideEntryLimit: limit) else {
            guard isMissingLinkOnTheWay else { return }
            throw missingLink.refusal
        }
        retracedFiles = found.files
    }

    /// Finds what SwiftLint lints in the workspace, to check the mirror against, where a pattern in `excluded` may
    /// match a path with `/private` in front, and the mirror holds something from `/tmp`, `/var` or `/etc` for a
    /// workspace elsewhere.
    ///
    /// SwiftLint takes with one what it lists in a folder there, by its real path, but not a Swift file an
    /// `included` entry names or a link leads to, whose path is without `/private`. The mirror has one path for both.
    mutating func retracePrivatePatterns(_ scope: MirrorScope, outsideEntryLimit limit: Int) throws {
        guard retracedFiles == nil, !scope.isUnderPrivate,
              externalFolders.contains(where: { MirrorPaths.hasTwoSpellings($0.original.path) }),
              let pattern = scope.walk.mergedEntries().excluded.map(\.url.path).first(where: { path in
                  MirrorLinkReach.hasGlob(path) && (path.hasPrefix("/private/")
                      || MirrorLinkReach.hasGlob(String(path.split(separator: "/").first ?? "")))
              }) else { return }
        guard case .finds(let found) = try scope.walk.run(outsideEntryLimit: limit) else {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration's `excluded` has the pattern \(pattern), which may match a path that starts "
                    + "with /private. SwiftLint may not match every file there with it. Write it relative to the "
                    + "configuration to simulate."
            )
        }
        retracedFiles = found.files
    }

    /// Finds the files outside the workspace that SwiftLint lints more than once.
    ///
    /// From a workspace elsewhere it lints one in `/tmp`, `/var` or `/etc` twice when it reaches it both with
    /// `/private` and without. The copies of those are beside the workspace's, where a file has just the one path.
    /// Where SwiftLint's walk can't be told, the simulation stops if there may be such a file.
    mutating func findRepeatedFiles(
        _ scope: MirrorScope,
        regions: MirrorRegions,
        outsideEntryLimit limit: Int
    ) throws {
        guard !externalFolders.isEmpty else { return }
        let included = scope.walk.mergedEntries().included.map(\.url)
        let filesWithSlash = included.filter { $0.hasDirectoryPath && SwiftLintPaths.isSwiftFile($0) }
        repeatedFiles.namedAsFolder = Set(filesWithSlash.map {
            SwiftLintFileWalk.key($0.resolvingSymlinksInPath().path)
        })

        guard !scope.isUnderPrivate,
              externalFolders.contains(where: { MirrorPaths.hasTwoSpellings($0.original.path) }) else { return }
        lintedFiles = retracedFiles
        if lintedFiles == nil, case .finds(let found) = try scope.walk.run(outsideEntryLimit: limit) {
            lintedFiles = found.files
        }
        if lintedFiles == nil, let file = fileNamedInFolder(of: regions, included: included) {
            throw MirrorUnsupportedSetupError(
                reason: "SwiftLint may lint \(file) twice, as it has two paths for what is in /tmp, /var and /etc, and "
                    + "which files it lints here can't be told."
            )
        }
        let inPrivate = (lintedFiles ?? []).filter(MirrorPaths.hasTwoSpellings).map(SwiftLintFileWalk.key)
        var once: Set<String> = []
        repeatedFiles.lintedTwice = Set(inPrivate.filter { !once.insert($0).inserted })
    }

    /// A Swift file in `/tmp`, `/var` or `/etc` that a link or an `included` entry leads to, in a folder that others
    /// lead to.
    private func fileNamedInFolder(of regions: MirrorRegions, included: [URL]) -> String? {
        let folders = (regions.beside + regions.externals).filter { MirrorPaths.hasTwoSpellings($0.real) }
        let container = URL(fileURLWithPath: "/")
        let linked = links.filter { $0.path.hasSuffix(".swift") }.compactMap { link -> String? in
            let folder = container.appendingPathComponent(link.path).deletingLastPathComponent()
            let place = folder.appendingPathComponent(link.destination).standardizedFileURL.path.dropFirst()
            return folders.first { place.hasPrefix($0.mirror + "/") }.map { $0.real + place.dropFirst($0.mirror.count) }
        }
        let named = included.filter { $0.pathExtension == "swift" }
            .map { MirrorPaths.unprivate($0.resolvingSymlinksInPath().path) }
            .filter { file in folders.contains { MirrorRegions.isInside(file, $0.real) } }
        return (linked + named).first
    }

    /// Recreates the links on the way to the folders `included` entries name beside the
    /// workspace (see ``MirrorHosted``), each pointing at the mirror of its target.
    mutating func placeHostedLinks(_ scope: MirrorScope, regions: MirrorRegions) throws {
        let holders = scope.hosted.linksToHolders.map { link in
            (link.path, link.target == scope.anchor ? "" : MirrorRegions.placeInContainer(of: link.target, in: scope))
        }
        let others = scope.hosted.links.map { link in
            (link, regions.mirrorPath(of: URL(fileURLWithPath: link).resolvingSymlinksInPath().path))
        }
        for (link, targetPath) in holders + others {
            guard let place = MirrorRegions.placeInContainer(of: link, in: scope), let targetPath else {
                let target = URL(fileURLWithPath: link).resolvingSymlinksInPath().path
                throw MirrorUnsupportedSetupError(
                    reason: "The configuration's `included` runs through the symlink at \(link) to \(target), "
                        + "which a copy of the workspace can't hold where SwiftLint finds it."
                )
            }
            // A link in a folder the mirror holds anyway is there already.
            guard !links.contains(where: { $0.path == place }) else { continue }
            let folder = place.split(separator: "/").dropLast().joined(separator: "/")
            links.append(Link(path: place, destination: Self.linkDestination(from: folder, to: targetPath)))
            linkedFolderPaths.append(targetPath)
        }
    }
}
