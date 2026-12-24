//
//  MirrorDataVolumeEntries.swift
//  SwiftLintRuleStudio
//
//  What `included` names through `/System/Volumes/Data`, a second path macOS has for most of the disk.
//

import Foundation

/// The `included` and `excluded` entries that SwiftLint reads as something else than they say, for the mirror's configs
/// to have what it makes of them.
nonisolated struct MirrorEntryReadings: Sendable {
    /// For a workspace in `/tmp`, `/var` or `/etc`; nil for any other, where a path has no `/private` to drop.
    var inPrivate: MirrorPrivateEntries?
    var dataVolume = MirrorDataVolumeEntries()
}

/// What SwiftLint makes of the `included` entries that lead through `/System/Volumes/Data`, where that isn't what they
/// say.
///
/// With something excluded it lists a folder by its real path, without that prefix. So a file it finds there is the one
/// it finds by that path, and an exclusion matches it there. A Swift file keeps the path as written, and is linted once
/// for each. A pattern can have both, so the mirror's configs have what it matches in its place. With nothing
/// excluded, only what `**` finds further down is without the prefix.
///
/// An exclusion by the same path in another config doesn't cancel the entry in SwiftLint, as it would written alike in
/// the mirror. So a folder has a slash at its end there, and SwiftLint matches the exclusion as in the workspace.
nonisolated struct MirrorDataVolumeEntries: Sendable {
    private static let prefix = "/System/Volumes/Data"

    private let paths: [MirrorPrivateEntries.Key: [String]]

    /// `included` is what the merged configuration, which excludes `excludedPatterns`, keeps of what `configs` include.
    /// `excludesAnything` is whether it has an exclusion at all, which may match nothing.
    init(
        included: [SwiftLintFileWalk.Entry],
        of configs: [SwiftLintFileWalk.Config],
        excludedPatterns: [String],
        excludesAnything: Bool,
        workspace: URL
    ) {
        let isInPrivate = MirrorScope.isUnderPrivate(workspace)
        var found: [MirrorPrivateEntries.Key: [String]] = [:]
        for entry in included where Self.withoutPrefix(entry.url.path) != nil {
            let config = configs[entry.config]
            let written = config.included[entry.index]
            let isPattern = MirrorLinkReach.isPattern(entry.url.path)
            guard excludesAnything || isPattern && entry.url.path.contains("**") else { continue }
            let matches = isPattern
                ? SwiftLintPaths.resolveGlob(entry.url, workingDirectory: workspace)
                : [entry.url]
            let listed = matches.map { url -> String? in
                if SwiftLintPaths.isSwiftFile(url) { return url.path }
                guard SwiftLintPaths.isDirectory(url) else { return isPattern ? "" : nil }
                guard excludesAnything else { return url.path + "/" }
                // SwiftLint finds nothing by a link.
                guard MirrorPaths.folderLinkTarget(url.path) == nil else { return "" }
                return Self.listedFolder(url.path, isInPrivate: isInPrivate).map { $0 + "/" }
            }
            // What can't be told stays as written.
            guard !listed.contains(nil) else { continue }
            let named = listed.compactMap(\.self).filter { !$0.isEmpty }
            let all = Set(named)
            let kept = named.compactMap { Self.entry(for: $0, among: all, excluding: excludedPatterns) }
            guard kept.count == named.count else { continue }
            found[.init(config: config.file?.path, entry: written)] = NSOrderedSet(array: kept).array as? [String]
        }
        paths = found
    }

    /// No such entries.
    init() {
        paths = [:]
    }

    /// The paths to include for `entry`, its variables filled in, from the `included` of the config at `config`, which
    /// is nil for the root config: none where SwiftLint finds nothing. Nil when it reads the entry as written.
    func paths(of entry: String, in config: URL?) -> [String]? {
        paths[.init(config: config?.path, entry: entry)]
    }

    /// An entry that names `path`, one of `matches`, and nothing else but others of them. Nil when there is none.
    ///
    /// It is a pattern, with a `?` for a character, where one of `exclusions` names the same path and that has the
    /// name of a Swift file: the slash doesn't keep those two apart. So it is where the path would be a pattern
    /// itself, one that may not match the item with that name.
    private static func entry(for path: String, among matches: Set<String>, excluding exclusions: [String]) -> String? {
        let plain = path.hasSuffix("/") ? String(path.dropLast()) : path
        let isPattern = MirrorLinkReach.isPattern(path)
        guard isPattern || plain.hasSuffix(".swift")
            && exclusions.contains(where: { $0.caseInsensitiveCompare(plain) == .orderedSame }) else {
            return path
        }
        let candidates = isPattern
            ? [String(path.map { "*?[]{}".contains($0) ? "?" : $0 })]
            : plain.indices.reversed().prefix { plain[$0] != "/" }.filter { plain[$0].isASCII }.map { index in
                path.replacingCharacters(in: index...index, with: "?")
            }
        return candidates.first { pattern in
            SwiftLintPaths.resolveGlob(URL(fileURLWithPath: pattern), workingDirectory: URL(fileURLWithPath: "/"))
                .allSatisfy { matches.contains($0.path) || matches.contains($0.path + "/") }
        }
    }

    /// The path SwiftLint lists the folder at `path` by, which goes through no link.
    ///
    /// Nil when it has no other path, and for one in `/tmp`, `/var` or `/etc` for a workspace elsewhere. The mirror
    /// would have to go through those links, and hold all that is there.
    private static func listedFolder(_ path: String, isInPrivate: Bool) -> String? {
        var folder = path
        if let short = withoutPrefix(path) {
            // What isn't on that volume alone has no other path, or another item is there.
            guard MirrorPaths.isSameItem(components(of: path), components(of: short)) else { return nil }
            folder = short
        }
        let listed = URL(fileURLWithPath: folder).resolvingSymlinksInPath().path
        let real = withoutPrefix(listed) ?? listed
        guard isInPrivate || !MirrorScope.isUnderPrivate(URL(fileURLWithPath: real)) else { return nil }
        return MirrorPaths.unprivate(real)
    }

    private static func components(of path: String) -> ArraySlice<String> {
        ["/"] + path.split(separator: "/").map(String.init)
    }

    private static func withoutPrefix(_ path: String) -> String? {
        path.lowercased().hasPrefix(prefix.lowercased() + "/") ? String(path.dropFirst(prefix.count)) : nil
    }
}
