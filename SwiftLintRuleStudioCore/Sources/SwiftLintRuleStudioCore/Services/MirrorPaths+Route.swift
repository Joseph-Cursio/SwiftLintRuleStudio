//
//  MirrorPaths+Route.swift
//  SwiftLintRuleStudio
//
//  The way down a path, through the links on it.
//

import Foundation

nonisolated extension MirrorPaths {
    /// Where the way down a path leads through the links on it, as far as the mirror must recreate
    /// them.
    struct Route {
        /// The links on the way to a folder that holds the workspace, and that folder's real path.
        var holders: [MirrorHosted.FolderLink] = []
        /// The first link to any other folder. What lies past it is in that folder's mirror.
        var link: String?
        /// The real folder the way leads to, up to ``link`` when it goes through one.
        var end = ""
        /// Whether ``end`` holds the workspace.
        var endsAboveWorkspace = false
        /// Whether the last step of the way is a link to a folder.
        var endsAtLink = false
        /// How many steps lead to ``link``, or to ``end`` without one.
        var steps = 0
        /// Every link on the way, up to ``link``.
        var links: [String] { holders.map(\.path) + [link].compactMap(\.self) }
    }

    /// The way down `components` from the folder `base` names, for a workspace at `workspace`.
    static func route(along components: [String], under base: [String], toward workspace: String) -> Route {
        var route = Route()
        var folder = "/" + base.dropFirst().joined(separator: "/")
        for component in components {
            folder = asOnDisk([component], under: folder)
            route.endsAtLink = false
            route.steps += 1
            guard let target = folderLinkTarget(folder) else { continue }
            // `/tmp`, `/var` and `/etc` lead to the folders of that name in `/private`, which a path here is without.
            // SwiftLint lists one of those too, though it finds nothing from any other link.
            guard target != folder else { continue }
            guard holds(target, workspace) else {
                route.link = folder
                route.endsAtLink = route.steps == components.count
                break
            }
            route.holders.append(MirrorHosted.FolderLink(path: folder, target: target))
            route.endsAtLink = true
            folder = target
        }
        route.end = folder
        route.endsAboveWorkspace = route.link == nil && holds(folder, workspace)
        return route
    }

    /// Whether `folder` holds `workspace` and isn't it.
    private static func holds(_ folder: String, _ workspace: String) -> Bool {
        folder != workspace && MirrorRegions.isInside(workspace, folder)
    }
}
