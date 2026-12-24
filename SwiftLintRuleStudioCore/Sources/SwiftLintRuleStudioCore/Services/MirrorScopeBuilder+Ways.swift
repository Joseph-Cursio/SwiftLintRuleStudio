//
//  MirrorScopeBuilder+Ways.swift
//  SwiftLintRuleStudio
//
//  How SwiftLint gets from the workspace to what an `included` entry names, through which links.
//

import Foundation

nonisolated extension MirrorScopeBuilder {
    /// How the mirror gets SwiftLint to what an `included` entry names.
    enum Way {
        /// It finds nothing there.
        case nothing
        /// At the path the entry spells, no link recreated.
        case asSpelled
        /// Through the links on the way, recreated.
        case through(MirrorPaths.Route)
    }

    /// The way to the `included` entry `target`, up to its first glob.
    ///
    /// With `excluded` set SwiftLint lists a folder beside the workspace by its real path (see
    /// ``MirrorHosted``), and nothing from an entry that is itself a link. Without, it lists one as
    /// spelled, so the links on the way needn't be there, unless an entry is itself one. An entry in
    /// the workspace leads beside it only through a link to a folder holding it.
    func way(to target: Target) -> Way {
        let common = commonPrefixCount(target.components)
        let below = target.components.dropFirst(common)
        let literal = MirrorLinkReach.literal(of: below, in: target.components)
        let base = Array(rootComponents.prefix(common))
        let route = MirrorPaths.route(along: literal, under: base, toward: root.path)
        if !route.holders.isEmpty {
            let path = (base + literal).dropFirst().joined(separator: "/")
            guard FileManager.default.fileExists(atPath: "/" + path) else { return .nothing }
        }
        if common == rootComponents.count {
            guard !route.holders.isEmpty else { return .asSpelled }
        } else if !excludesAnything {
            let isLink = MirrorPaths.folderLinkTarget(MirrorPaths.asOnDisk(literal, under: base)) != nil
            return isLink || !recreatedLinks.isDisjoint(with: route.links) ? .through(route) : .asSpelled
        }
        let isWalkedFrom = !excludesAnything || !route.endsAtLink || literal.count < below.count
        return isWalkedFrom ? .through(route) : .nothing
    }

    /// How many folders above the workspace the furthest folder is that the links on the way to
    /// the `included` entry `target` lead to (see ``MirrorHosted/linksToHolders``), or 0.
    func climbThroughLinks(to target: Target) -> Int {
        guard case .through(let route) = way(to: target) else { return 0 }
        let folders = route.holders.map { URL(fileURLWithPath: $0.target).pathComponents.count }
        return folders.map { rootComponents.count - $0 }.max() ?? 0
    }

    /// Whether a link on the way to an `included` entry leads to the folder `climb` levels above the
    /// workspace, which has no config, though one above it does.
    ///
    /// SwiftLint looks up the path the entry spells, so it goes on from there to the folder holding the
    /// link, not to the one above. The container must then stand for the next folder up: the config
    /// from above goes in its top, where the link must not lead.
    func isHolderShort(ofConfigAbove climb: Int) -> Bool {
        let folder = folder(above: climb)
        let isLedTo = includedTargets.contains { target in
            guard case .through(let route) = way(to: target) else { return false }
            return route.holders.contains { $0.target == folder }
        }
        guard isLedTo, let above = WorkspaceMirrorPlan.nearestConfig(
            from: URL(fileURLWithPath: folder),
            fileManager: .default,
            skipping: configGraph
        ) else { return false }
        return above.deletingLastPathComponent().path != folder
    }

    /// Whether the folder `climb` levels above the workspace has a config the configuration pulls in.
    func isReferencedConfig(above climb: Int) -> Bool {
        let folder = rootComponents.dropLast(climb).dropFirst() + [ConfigTreeDiscovery.configFileName]
        return configGraph.contains("/" + folder.joined(separator: "/"))
    }

    /// The folder `climb` levels above the workspace.
    func folder(above climb: Int) -> String {
        "/" + rootComponents.dropLast(climb).dropFirst().joined(separator: "/")
    }

    /// Refuses a configuration whose entries can't be written for a mirror whose container stands for `folder`.
    func checkPatterns(from folder: String) throws {
        // SwiftLint makes each entry a pattern starting with its config's path, where `[` starts a
        // set of characters; the container, elsewhere, takes the folder's path away.
        if folder.contains("["), excludesAnything || includesAnything {
            throw MirrorUnsupportedSetupError(
                reason: "The workspace is in \(folder), whose path holds a `[`. SwiftLint reads the "
                    + "configuration's `included` and `excluded` entries as patterns starting with that path, where "
                    + "`[` starts a set of characters, so they don't name the folders they're written for."
            )
        }
        // The mirror writes each `excluded` entry to name its place in the container (see
        // ``MirrorPaths/mirroredExclusion(_:base:anchor:outsideFolders:)``); one
        // starting above the folder the container stands for has none.
        if let above = excludedPatterns.first(where: { MirrorPaths.startsAbove($0, folder) }) {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration's `excluded` has \(above), which starts above \(folder), the folder a copy "
                    + "of the workspace stands for."
            )
        }
        // There the container stands for `/` and `/private` both, and a wildcard for either.
        if folder == "/", readings.inPrivate != nil, let wild = excludedPatterns.first(where: { pattern in
            pattern.split(separator: "/").first.map { MirrorLinkReach.hasGlob(String($0)) } ?? true
        }) {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration's `excluded` has \(wild), which starts with a wildcard at the top of the "
                    + "disk. For a workspace under /private a copy may match it differently."
            )
        }
        if let pattern = patternsPastPrivate.first {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration's `included` has the pattern \(pattern), an absolute path outside "
                    + "/private. SwiftLint finds only some of the files there by it from a workspace in /tmp or /var."
            )
        }
    }

    /// Whether an exclusion takes the whole of `folder`, or may match anything right in it, as `../.*` does in
    /// the folder holding the workspace.
    func isExcludedInto(_ folder: String) -> Bool {
        excludedPatterns.contains { pattern in
            guard let place = MirrorPaths.place(pattern, in: folder) else { return false }
            return place.split(separator: "/").first.map { MirrorLinkReach.hasGlob(String($0)) } ?? true
        }
    }

    /// `components`, an absolute path's, as ``MirrorLinkReach`` holds an entry.
    func relativeToRoot(_ components: [String]) -> [String] {
        let common = commonPrefixCount(components)
        return Array(repeating: "..", count: rootComponents.count - common) + components.dropFirst(common)
    }

    func isFile(_ target: Target) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: target.path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    /// Refuses the `included` entry `entry`, filled in, when it is a pattern spelled with the `/private`
    /// macOS hides: in the first config SwiftLint finds nothing for one.
    func checkPattern(_ entry: String, written: String) throws {
        let start = WorkingDirectoryVariable.starts(entry) ? workingDirectory.path : ""
        let path = start + entry.dropFirst(start.isEmpty ? 0 : WorkingDirectoryVariable.reference.count)
        guard MirrorLinkReach.isPattern(path), MirrorPaths.unprivate(path) != path else { return }
        throw MirrorUnsupportedSetupError(
            reason: "The configuration's `included` has the pattern \(written), whose path starts with /private. "
                + "SwiftLint may find nothing for one like that. Write it relative to the configuration to simulate."
        )
    }

    /// The `included` entries as ``MirrorLinkReach`` holds them, and what beside the workspace
    /// the mirror must hold for them.
    func placeIncluded(anchorCount: Int) throws -> Included {
        var included = Included()
        for target in includedTargets {
            let common = commonPrefixCount(target.components)
            let below = Array(target.components.dropFirst(common))
            included.entries.append(relativeToRoot(target.components))
            let literal = MirrorLinkReach.literal(of: below, in: target.components)
            let isBeside = common < rootComponents.count
            if isBeside {
                guard !literal.isEmpty else {
                    throw MirrorUnsupportedSetupError(
                        reason: "The configuration's `included` names \(target.written), a folder holding the "
                            + "workspace, or a pattern over one."
                    )
                }
                try checkReserved(
                    (rootComponents.prefix(common) + literal).dropFirst(anchorCount).joined(separator: "/"),
                    written: target.written,
                    config: target.config
                )
            }
            switch way(to: target) {
            case .nothing:
                continue

            case .asSpelled:
                if isBeside {
                    included.hosted.add(MirrorPaths.asOnDisk(literal, under: Array(rootComponents.prefix(common))))
                }

            case .through(let route):
                guard !route.endsAboveWorkspace else {
                    throw MirrorUnsupportedSetupError(
                        reason: "\(target.config) names \(target.written) in `included`, which leads through a "
                            + "symlink to \(route.end), a folder that holds the workspace."
                    )
                }
                let place = URL(fileURLWithPath: route.link ?? route.end).pathComponents
                included.rewritten.append(relativeToRoot(place) + below.dropFirst(route.steps))
                let isSpelled = !excludesAnything || literal.count < below.count || isFile(target)
                included.hosted.add(route, workspace: root.path, isSpelled: isSpelled)
            }
        }
        return included
    }

    /// Refuses a path whose first folder in the container is one the container keeps for itself.
    func checkReserved(_ path: String, written: String, config: String) throws {
        let first = path.split(separator: "/").first.map(String.init) ?? ""
        guard ![MirrorScope.outsideFolderName, MirrorScope.lockFileName].contains(first) else {
            throw MirrorUnsupportedSetupError(
                reason: "\(config) names \(written), under a folder named \(first), which the simulation keeps "
                    + "for itself."
            )
        }
    }
}
