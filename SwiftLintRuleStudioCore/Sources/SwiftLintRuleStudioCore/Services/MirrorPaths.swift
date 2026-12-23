//
//  MirrorPaths.swift
//  SwiftLintRuleStudio
//
//  Path arithmetic the simulation mirror shares: standardizing a path, placing one in the
//  container, and writing an `excluded` entry so it names in the mirror what it names in the
//  workspace.
//

import Foundation

nonisolated enum MirrorPaths {
    /// What lies between the slashes of `path`, which may be nothing, as in `..//kit`.
    static func components(of path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    }

    /// `components` with `.` dropped and each `..` taking the one before it, as SwiftLint
    /// standardizes a relative path joined to its folder. That one may be empty: `..//../kit` climbs one
    /// folder, not two.
    static func standardized(_ components: [String]) -> [String] {
        var result: [String] = []
        for component in components where component != "." {
            if component == "..", result.count > 1 {
                result.removeLast()
            } else if component != ".." {
                result.append(component)
            }
        }
        return result.filter { !$0.isEmpty }
    }

    /// The `excluded` entry `entry`, from a config read relative to the folder `base`, as
    /// SwiftLint makes it absolute: `~/` expanded, and a relative one joined to `base`, then
    /// standardized. Nil for one starting with `${PWD}`, which names the folder SwiftLint runs in.
    static func absolute(_ entry: String, base: String) -> String? {
        guard !entry.hasPrefix("${PWD}") else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let expanded = entry.hasPrefix("~/") ? home + entry.dropFirst() : entry
        // Standardizing an absolute path with a `..` in it, Foundation follows the links there.
        if expanded.hasPrefix("/"), expanded.split(separator: "/").contains("..") {
            return URL(filePath: expanded, directoryHint: .notDirectory).standardizedFileURL.path
        }
        let joined = expanded.hasPrefix("/") ? expanded : base + "/" + expanded
        let components = standardized(["/"] + Self.components(of: joined))
        return "/" + components.dropFirst().joined(separator: "/")
    }

    /// The `excluded` entry `written` in a config read relative to the folder `base`, as an absolute pattern,
    /// its variables filled in and `${PWD}` for the workspace at `workspaceRoot`.
    static func exclusionPattern(_ written: String, base: URL, workspaceRoot: URL) -> String {
        let filled = ConfigPathVariables.fillExclusion(written, workspaceRoot: workspaceRoot)
        let (entry, entryBase) = WorkingDirectoryVariable.expand(filled, in: base, workspaceRoot: workspaceRoot)
        return unprivate(absolute(entry, base: entryBase.path) ?? entry)
    }

    /// The absolute `pattern` without its `/private` under `/tmp`, `/var` or `/etc`, which are the same
    /// folders with and without it, as the mirror spells paths; anywhere else as written. In a workspace there
    /// SwiftLint may tell the two spellings apart (see ``MirrorPrivateEntries``).
    static func unprivate(_ pattern: String) -> String {
        let rest = pattern.dropFirst("/private".count)
        let isFirmlinked = ["/tmp", "/var", "/etc"].contains { rest == $0 || rest.hasPrefix($0 + "/") }
        return pattern.hasPrefix("/private/") && isFirmlinked ? String(rest) : pattern
    }

    /// `path`, a config's `included` entry or linked config with its variables filled in, as the mirror's
    /// copy of the config in the folder `base` has it. One written absolute, or from `~/` or `${PWD}`,
    /// is written from `base`, as absolute it would name the original there; and an empty one, which
    /// names `base`, as `.`.
    ///
    /// Only a relative path spells `base` with the `/private` macOS hides, and the copy is there too; what
    /// the config names in `/tmp`, `/var` or `/etc` is then with it.
    static func fromFolder(_ path: String, base: String, workspaceRoot: URL) -> String {
        guard !path.isEmpty else { return "." }
        let filled = WorkingDirectoryVariable.starts(path)
            ? workspaceRoot.path + path.dropFirst(WorkingDirectoryVariable.reference.count)
            : path
        guard filled.hasPrefix("/") || filled.hasPrefix("~/"),
              let absolute = absolute(filled, base: base) else { return path }
        let endsInSlash = namesFolder(filled)
        let target = unprivate(absolute)
        guard unprivate(base) == base else {
            let isHidden = unprivate("/private" + target) == target
            return written(from: base, to: (isHidden ? "/private" : "") + target, endsInSlash: endsInSlash)
        }
        return written(from: base, to: target, endsInSlash: endsInSlash)
    }

    /// Whether SwiftLint takes `path` for a folder by how it is written: `Gen/`, and so `Gen/.` and
    /// `Gen/Sub/..` too.
    static func namesFolder(_ path: String) -> Bool {
        ["", ".", ".."].contains(components(of: path).last)
    }

    /// The path to write for `target` in a config in `folder`. SwiftLint compares what configs include
    /// and exclude as URLs, which tell `Gen/` from `Gen`, so it ends in a slash only when `endsInSlash`;
    /// `.` does.
    private static func written(from folder: String, to target: String, endsInSlash: Bool) -> String {
        let relative = WorkspaceMirrorPlan.relative(from: folder, to: target)
        guard relative.isEmpty else { return relative + (endsInSlash ? "/" : "") }
        guard !endsInSlash, let name = folder.split(separator: "/").last else { return "." }
        return "../" + name
    }

    /// The path to write for `place`, a path in the container, in the copy of a config read relative to
    /// the folder `base`: up to the top of the container, which stands for `anchor`, and down again by
    /// the names `place` has.
    ///
    /// SwiftLint reads a config from its folder as another config spells it (`parent_config:
    /// ../WS/base.yml`), and minds case when it compares what configs include and exclude. Written from
    /// that folder, `place` would be in its case too.
    private static func fromTop(_ place: String, base: String, anchor: String, endsInSlash: Bool) -> String {
        let depth = base.split(separator: "/").count - anchor.split(separator: "/").count
        let path = (Array(repeating: "..", count: max(depth, 0)) + [place]).filter { !$0.isEmpty }
        return path.isEmpty ? "." : path.joined(separator: "/") + (endsInSlash ? "/" : "")
    }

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

    /// The path of `components` below the folder `base` names, each as the disk spells it: an entry
    /// may differ in case on a volume that ignores it, and the mirror holds a folder once however
    /// many ways its name is written.
    static func asOnDisk(_ components: [String], under base: [String]) -> String {
        asOnDisk(components, under: "/" + base.dropFirst().joined(separator: "/"))
    }

    static func asOnDisk(_ components: [String], under folder: String) -> String {
        components.reduce(folder) { folder, component in
            let parent = folder == "/" ? "" : folder
            let values = try? URL(fileURLWithPath: parent + "/" + component).resourceValues(forKeys: [.nameKey])
            return parent + "/" + (values?.name ?? component)
        }
    }

    /// Whether two absolute paths' components lead to one item on disk. A link isn't what it leads to.
    static func isSameItem(_ first: ArraySlice<String>, _ second: ArraySlice<String>) -> Bool {
        func identity(_ components: ArraySlice<String>) -> [UInt64]? {
            var info = stat()
            guard lstat("/" + components.dropFirst().joined(separator: "/"), &info) == 0 else { return nil }
            return [UInt64(bitPattern: Int64(info.st_dev)), info.st_ino]
        }
        guard let item = identity(first) else { return false }
        return item == identity(second)
    }

    /// Whether `folder` holds `workspace` and isn't it.
    private static func holds(_ folder: String, _ workspace: String) -> Bool {
        folder != workspace && MirrorRegions.isInside(workspace, folder)
    }

    /// The real path of the folder the symlink at `path` leads to; nil when it isn't one.
    static func folderLinkTarget(_ path: String) -> String? {
        guard (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil else { return nil }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else {
            return nil
        }
        return URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }

    /// The path of the absolute `pattern` below `folder`: "" for `folder` itself, nil when it
    /// doesn't lie there. Its folders up to the first glob decide, in any case, as SwiftLint matches
    /// `excluded`.
    static func place(_ pattern: String, in folder: String) -> String? {
        let (literal, rest) = split(pattern)
        let above = folder.split(separator: "/").map(String.init)
        guard sharedCount(literal, above) == above.count else { return nil }
        return (literal.dropFirst(above.count) + rest).joined(separator: "/")
    }

    /// Whether the absolute `pattern` starts above `folder`: its folders up to the first glob
    /// hold `folder` and aren't it, so it may take everything there, or match part way down.
    static func startsAbove(_ pattern: String, _ folder: String) -> Bool {
        let literal = split(pattern).literal
        let components = folder.split(separator: "/").map(String.init)
        return literal.count < components.count && sharedCount(literal, components) == literal.count
    }

    /// How many leading components two paths share, ignoring case.
    private static func sharedCount(_ first: [String], _ second: [String]) -> Int {
        zip(first, second).prefix { $0.caseInsensitiveCompare($1) == .orderedSame }.count
    }

    /// The `included` entry to write in the mirror for `entry`, its variables filled in, from a config read
    /// relative to the folder `base`: as ``mirroredExclusion(_:base:anchor:outsideFolders:)`` writes an
    /// exclusion, so that one naming the same path cancels it there too. An empty one, or one from a `base`
    /// under `/private`, is written as ``fromFolder(_:base:workspaceRoot:)`` does.
    static func mirroredInclusion(
        _ entry: String,
        base: String,
        workspaceRoot: URL,
        anchor: String,
        outsideFolders: [WorkspaceMirrorPlan.ExternalFolder]
    ) -> String {
        guard !entry.isEmpty, unprivate(base) == base else {
            return fromFolder(entry, base: base, workspaceRoot: workspaceRoot)
        }
        let filled = WorkingDirectoryVariable.starts(entry)
            ? workspaceRoot.path + entry.dropFirst(WorkingDirectoryVariable.reference.count)
            : entry
        guard let pattern = absolute(filled, base: base), needsRewriting(filled, base: base, anchor: anchor) else {
            return entry
        }
        let place = placeInContainer(pattern, anchor: anchor, outsideFolders: outsideFolders)
        return fromTop(place, base: base, anchor: anchor, endsInSlash: namesFolder(filled))
    }

    /// The `excluded` entry to write in the mirror for `entry`, from a config read relative to the
    /// folder `base`. One written relative that stays below `anchor`, the folder the container stands
    /// for, names the same there as written; any other, absolute or climbing above it, is written
    /// relative too, to its place in the container (see ``placeInContainer(_:anchor:outsideFolders:)``).
    /// One starting above an outside folder the mirror copies has no place there, so the simulation
    /// stops.
    static func mirroredExclusion(
        _ entry: String,
        base: String,
        anchor: String,
        outsideFolders: [WorkspaceMirrorPlan.ExternalFolder]
    ) throws -> String {
        guard let pattern = absolute(entry, base: base), needsRewriting(entry, base: base, anchor: anchor) else {
            return entry
        }
        if place(pattern, in: anchor) == nil,
           let folder = outsideFolders.first(where: { startsAbove(pattern, $0.original.path) }) {
            throw startsAboveError(entry, folder)
        }
        let place = placeInContainer(pattern, anchor: anchor, outsideFolders: outsideFolders)
        return fromTop(place, base: base, anchor: anchor, endsInSlash: namesFolder(entry))
    }

    /// The `excluded` entries to write in the mirror for `entry`, which names the absolute `pattern`, beside the
    /// one ``mirroredExclusion(_:base:anchor:outsideFolders:)`` gives: one for each of `copies` that `pattern`
    /// takes something in. That one may be among them.
    ///
    /// SwiftLint ignores case in `excluded`, so where the disk tells `lib` from `LIB` one entry takes both; and
    /// where the workspace is in `top`, one naming something in it takes the same in `TOP`. In the container
    /// their copies have no name in common.
    ///
    /// Only for an entry the merged configuration keeps: an inclusion that cancels it cancels just the first.
    static func furtherExclusions(
        for entry: String,
        naming pattern: String,
        base: String,
        anchor: String,
        copies: [WorkspaceMirrorPlan.OutsideCopy]
    ) throws -> [String] {
        try copies.compactMap { copy in
            // What lies in `anchor` has its own place in the container, where the first entry matches it in any
            // case.
            guard !MirrorRegions.isInside(copy.folder.original.path, anchor) else { return nil }
            let takesAll = try startsAbove(pattern, copy.folder.original.path) && takesAll(of: copy, entry, pattern)
            return (takesAll ? copy.folder.path : placeInCopy(of: copy.folder, pattern)).map {
                fromTop($0, base: base, anchor: anchor, endsInSlash: namesFolder(entry))
            }
        }
    }

    /// Whether `pattern`, which starts above the folder `copy` is of, takes all that SwiftLint could lint there,
    /// and not nothing. Between the two there is no entry to write for `entry`, so the simulation stops.
    private static func takesAll(
        of copy: WorkspaceMirrorPlan.OutsideCopy,
        _ entry: String,
        _ pattern: String
    ) throws -> Bool {
        // Without a glob it takes the folder it names, and all in it.
        guard !split(pattern).rest.isEmpty else { return true }
        let matchers = SwiftLintFilenameMatcher.Counting.allCases.flatMap {
            SwiftLintFilenameMatcher.matchers(forExcluded: pattern, counting: $0)
        }
        let verdicts = copy.contents().map { path in matchers.map { $0?.match(path) ?? .unknown } }
        if verdicts.joined().allSatisfy({ $0 == .differs }) { return false }
        guard verdicts.allSatisfy({ $0.contains(.matches) && !$0.contains(.unknown) }) else {
            throw startsAboveError(entry, copy.folder)
        }
        return true
    }

    private static func startsAboveError(
        _ entry: String,
        _ folder: WorkspaceMirrorPlan.ExternalFolder
    ) -> MirrorUnsupportedSetupError {
        MirrorUnsupportedSetupError(
            reason: "The configuration's `excluded` has \(entry), which starts above \(folder.original.path), "
                + "a folder the workspace's symlinks reach that a copy of the workspace holds elsewhere."
        )
    }

    /// The place in the container of the absolute `pattern` in the copy of `folder`; nil when it doesn't lie
    /// there.
    private static func placeInCopy(of folder: WorkspaceMirrorPlan.ExternalFolder, _ pattern: String) -> String? {
        place(pattern, in: folder.original.path).map { below in
            [folder.path, below].filter { !$0.isEmpty }.joined(separator: "/")
        }
    }

    /// The place in the container of the absolute `pattern`: below `anchor`, or in the copy of one of
    /// `outsideFolders`.
    ///
    /// One that spells `anchor` in another case goes there by way of the folder that holds the container, as a
    /// pattern. SwiftLint excludes what it names all the same, but minds case when it compares that with what a
    /// config includes, so the two must stay apart. Only an exclusion can be such a pattern in the end: SwiftLint
    /// reads no file by an inclusion another config excludes, and any other raises `anchor` above what it spells
    /// its own way.
    ///
    /// Anything else the mirror doesn't hold, as SwiftLint lints nothing there. It has a place all the
    /// same, one where nothing is: SwiftLint still drops what one config includes when another excludes
    /// it, and takes the two for the same path only when both lead to one place.
    private static func placeInContainer(
        _ pattern: String,
        anchor: String,
        outsideFolders: [WorkspaceMirrorPlan.ExternalFolder]
    ) -> String {
        if let place = place(pattern, in: anchor) {
            guard !MirrorRegions.isInside(unprivate(pattern), anchor) else { return place }
            return ["..", MirrorScope.containerPattern, place].filter { !$0.isEmpty }.joined(separator: "/")
        }
        // One outside folder may lie in another, whose copy then doesn't hold it: the inner one first. Where
        // the disk tells names apart by case, two may differ in case only: the one spelled as here first, and
        // the other by ``furtherExclusions(for:naming:base:anchor:copies:)``.
        let holders = outsideFolders
            .filter { place(pattern, in: $0.original.path) != nil }
            .sorted { $0.original.path.count > $1.original.path.count }
        let spelled = holders.first { MirrorRegions.isInside(unprivate(pattern), $0.original.path) }
        let copied = (spelled ?? holders.first).flatMap { placeInCopy(of: $0, pattern) }
        return copied ?? "\(MirrorScope.outsideFolderName)/\(MirrorScope.absentFolderName)" + unprivate(pattern)
    }

    /// Whether `entry` names anything but where it is written relative to: absolute, from `~/`,
    /// or climbing above `anchor` on the way.
    private static func needsRewriting(_ entry: String, base: String, anchor: String) -> Bool {
        guard !entry.hasPrefix("/"), !entry.hasPrefix("~/") else { return true }
        let anchorDepth = anchor.split(separator: "/").count
        var depth = base.split(separator: "/").count
        for component in components(of: entry) where component != "." {
            depth += component == ".." ? -1 : 1
            if depth < anchorDepth { return true }
        }
        return false
    }

    /// The components of the absolute `pattern`, without a `/private` that ``unprivate(_:)`` drops, split
    /// before the first that holds a glob.
    private static func split(_ pattern: String) -> (literal: [String], rest: [String]) {
        let components = unprivate(pattern).split(separator: "/").map(String.init)
        let globAt = components.firstIndex(where: MirrorLinkReach.hasGlob) ?? components.count
        return (Array(components[..<globAt]), Array(components[globAt...]))
    }
}
