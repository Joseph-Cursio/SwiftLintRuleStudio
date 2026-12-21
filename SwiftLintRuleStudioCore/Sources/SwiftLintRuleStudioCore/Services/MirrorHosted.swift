//
//  MirrorHosted.swift
//  SwiftLintRuleStudio
//
//  What beside the workspace a simulation mirror holds because an `included` entry names it.
//

import Foundation

/// What beside the workspace the mirror must hold for the `included` entries, by real path.
///
/// When a config excludes something, SwiftLint lists an entry's folder by its real path, matching
/// exclusions there and reaching it once however many routes lead there. So the mirror recreates
/// the links on the way and holds the folder where it really is, not where the entry spells it.
nonisolated struct MirrorHosted: Sendable, Equatable {
    /// A symlink, and the folder it leads to.
    struct FolderLink: Sendable, Equatable {
        let path: String
        let target: String

        /// Why the simulation stops when the mirror can't hold this link and SwiftLint goes through it.
        var refusal: MirrorUnsupportedSetupError {
            MirrorUnsupportedSetupError(
                reason: "SwiftLint goes through the symlink at \(path) to \(target), a folder that holds the "
                    + "workspace, and lints what is there, which a copy of the workspace doesn't hold."
            )
        }
    }

    /// Folders that `included` entries name.
    private(set) var folders: [String] = []
    /// Files that `included` entries name.
    private(set) var files: [String] = []
    /// The first symlink on the way to a folder an `included` entry names. The mirror holds all
    /// of what it points at.
    private(set) var links: [String] = []
    /// The symlinks before that which lead to a folder holding the workspace: SwiftLint only goes
    /// through one, back down to the workspace or a folder beside it. The mirror's container stands
    /// for that folder, or one above it, so it holds the link and only what lies past it.
    private(set) var linksToHolders: [FolderLink] = []
    /// The folders beside the workspace that hold those links, and the holding folders they lead to,
    /// where SwiftLint lints a file by the path an entry spells: it looks there for the config
    /// nearest the file.
    private(set) var configFolders: [String] = []

    /// Adds the folder or file an entry names at `path`.
    mutating func add(_ path: String) {
        var isFolder: ObjCBool = true
        if FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), !isFolder.boolValue {
            if !files.contains(path) { files.append(path) }
        } else if !folders.contains(path) {
            folders.append(path)
        }
    }

    /// Adds what the way `route` leads through and to, unless that is in the `workspace`. SwiftLint
    /// lints files there by the path spelled through the links when `isSpelled`.
    mutating func add(_ route: MirrorPaths.Route, workspace: String, isSpelled: Bool) {
        if isSpelled {
            let parents = route.links.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
            for folder in parents + route.holders.map(\.target)
            where !MirrorRegions.isInside(folder, workspace) && !configFolders.contains(folder) {
                configFolders.append(folder)
            }
        }
        for holder in route.holders where !linksToHolders.contains(holder) {
            linksToHolders.append(holder)
        }
        if let link = route.link {
            if !links.contains(link) { links.append(link) }
        } else if !route.endsAboveWorkspace, !MirrorRegions.isInside(route.end, workspace) {
            add(route.end)
        }
    }
}
