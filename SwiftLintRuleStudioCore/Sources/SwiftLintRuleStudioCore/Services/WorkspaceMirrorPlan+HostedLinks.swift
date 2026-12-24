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
