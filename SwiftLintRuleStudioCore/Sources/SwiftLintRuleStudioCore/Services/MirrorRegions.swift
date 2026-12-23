//
//  MirrorRegions.swift
//  SwiftLintRuleStudio
//
//  The real folders a simulation mirror reproduces, and where each goes in it.
//

import Foundation

/// The real folders the mirror reproduces, and where each goes in the mirror's container, which
/// stands for a folder holding the workspace (``MirrorScope/anchor``):
/// - the workspace, at the lint root;
/// - the outermost of the other folders in it that `included` entries name or links point into,
///   at their own places, so a path climbing out of the workspace (`../Shared`) means the same
///   in the mirror, and so do the configs between them and the container. One a link leads to may
///   hold the workspace: its copy then goes around the lint root;
/// - the outermost of the folders further out that links point into, in the container's
///   outside folder;
/// - the folders of outside files that file links point at or `included` entries name, holding
///   just those files, placed the same way. One may hold the workspace, or be the folder the
///   container stands for: its files then go around the lint root.
nonisolated struct MirrorRegions {
    struct Region {
        let real: String
        let mirror: String
    }

    /// A folder outside the workspace holding files that file links point at or `included` entries
    /// name — only those.
    struct FileRegion {
        let region: Region
        let files: [String]
        /// Whether it is in the folder holding the workspace, at its own place in the container.
        let isBeside: Bool

        /// Where `file`, one of ``files``, is in the mirror.
        func mirrorPath(of file: String) -> String {
            let name = URL(fileURLWithPath: file).lastPathComponent
            return region.mirror.isEmpty ? name : region.mirror + "/" + name
        }
    }

    let workspace: Region
    /// Folders in the folder the container stands for, at their own places in it. One may hold the
    /// workspace, which is in it once, at its own place too.
    let beside: [Region]
    /// Folders further out, in the container's outside folder.
    let externals: [Region]
    let fileRegions: [FileRegion]

    /// With `linkedFilesApart`, files that links point at in folders holding the workspace go in the
    /// outside folder too, each folder's beside the config nearest it.
    init(
        scope: MirrorScope,
        linkedFolders: Set<String>,
        linkedFiles: Set<String>,
        linkedFilesApart: Bool = false
    ) {
        workspace = Region(real: scope.workspaceRoot, mirror: scope.lintRoot)

        // Outermost only: two links into one folder then reach one copy of it, as SwiftLint
        // reaches one real folder and counts its files once.
        let outside = linkedFolders.filter { !Self.isInside($0, scope.workspaceRoot) }
        let folders = Self.outermost(scope.hosted.folders + outside)
        let further = folders.filter { Self.placeInContainer(of: $0, in: scope) == nil }
        // SwiftLint looks for what an entry names where the entry spells it, so a folder or file is there
        // even when a link leads to a folder further out that holds it too.
        let inPlace = Self.outermost(folders.filter { !further.contains($0) } + scope.hosted.folders)
        beside = inPlace.compactMap { folder in
            Self.placeInContainer(of: folder, in: scope).map { Region(real: folder, mirror: $0) }
        }
        externals = further.enumerated().map { index, folder in
            Region(real: folder, mirror: Self.outsidePath(index, of: folder))
        }

        func isLoose(_ file: String, outside folders: [String]) -> Bool {
            !([scope.workspaceRoot] + folders).contains { Self.isInside(file, $0) }
        }
        let namedFiles = Set(scope.hosted.files).filter { isLoose($0, outside: inPlace) }
        let named = Self.byFolder(namedFiles)
        let byFolder = Self.byFolder(linkedFiles.subtracting(namedFiles).filter { file in
            isLoose(file, outside: inPlace + further)
        })
        var nextOutside = further.count
        let namedRegions = named.keys.sorted().map { folder in
            let place = Self.placeOfFiles(in: folder, in: scope) ?? ""
            return FileRegion(region: Region(real: folder, mirror: place), files: named[folder] ?? [], isBeside: true)
        }
        fileRegions = namedRegions + byFolder.keys.sorted().map { folder in
            let files = byFolder[folder] ?? []
            let place = linkedFilesApart
                ? Self.besidePath(of: folder, in: scope)
                : Self.placeOfFiles(in: folder, in: scope)
            if let path = place {
                return FileRegion(region: Region(real: folder, mirror: path), files: files, isBeside: true)
            }
            defer { nextOutside += 1 }
            let region = Region(real: folder, mirror: Self.outsidePath(nextOutside, of: folder))
            return FileRegion(region: region, files: files, isBeside: false)
        }
    }

    /// The place in the outside folder of the copy of `folder`, the one numbered `number` there. The accents and
    /// the like in `folder`'s path are in it too, as they change what SwiftLint excludes in the copy.
    private static func outsidePath(_ number: Int, of folder: String) -> String {
        "\(MirrorScope.outsideFolderName)/\(number)\(StoredSpelling.marks(in: folder))/tree"
    }

    /// Where the real path `path` is in the mirror, or nil when no mirrored folder holds it.
    func mirrorPath(of path: String) -> String? {
        if let fileRegion = fileRegions.first(where: { $0.files.contains(path) }) {
            return fileRegion.mirrorPath(of: path)
        }
        for region in [workspace] + beside + externals where Self.isInside(path, region.real) {
            return path == region.real ? region.mirror : region.mirror + path.dropFirst(region.real.count)
        }
        return nil
    }

    /// Whether the mirror holds the real file at `path` where it is: a file a file region
    /// holds, or a `.swift` file in a mirrored folder.
    func isMirrored(file path: String) -> Bool {
        if fileRegions.contains(where: { $0.files.contains(path) }) { return true }
        return path.hasSuffix(".swift") && ([workspace] + beside + externals).contains { Self.isInside(path, $0.real) }
    }

    /// Whether `path` is `folder` or lies inside it. Every path lies inside `/`.
    static func isInside(_ path: String, _ folder: String) -> Bool {
        folder == "/" || path == folder || path.hasPrefix(folder + "/")
    }

    /// `folder`'s place in the container for a region of its own: in the folder the container
    /// stands for, not holding the workspace — or nil.
    static func besidePath(of folder: String, in scope: MirrorScope) -> String? {
        guard !isInside(scope.workspaceRoot, folder) else { return nil }
        return placeInContainer(of: folder, in: scope)
    }

    /// `folder`'s place in the container for some of its files alone: the container itself for the
    /// folder it stands for, or one in that, holding the workspace or not — or nil.
    static func placeOfFiles(in folder: String, in scope: MirrorScope) -> String? {
        folder == scope.anchor ? "" : placeInContainer(of: folder, in: scope)
    }

    /// The files in each folder, sorted.
    private static func byFolder(_ files: Set<String>) -> [String: [String]] {
        Dictionary(grouping: files.sorted()) { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
    }

    /// `folder`'s place in the container: beneath the folder the container stands for, and not
    /// under a name the container keeps for itself — or nil. Spelled as stored.
    static func placeInContainer(of folder: String, in scope: MirrorScope) -> String? {
        let anchor = scope.anchor == "/" ? "" : scope.anchor
        guard folder != scope.anchor, folder.hasPrefix(anchor + "/") else { return nil }
        let path = String(folder.dropFirst(anchor.count + 1))
        let first = path.split(separator: "/").first.map(String.init) ?? ""
        guard ![MirrorScope.outsideFolderName, MirrorScope.lockFileName].contains(first) else { return nil }
        return StoredSpelling.ending(of: folder, asLongAs: path)
    }

    /// The folders not inside another of them, sorted.
    private static func outermost(_ folders: some Collection<String>) -> [String] {
        var kept: [String] = []
        for folder in folders.sorted(by: { $0.count < $1.count })
        where !kept.contains(where: { isInside(folder, $0) }) {
            kept.append(folder)
        }
        return kept.sorted()
    }
}
