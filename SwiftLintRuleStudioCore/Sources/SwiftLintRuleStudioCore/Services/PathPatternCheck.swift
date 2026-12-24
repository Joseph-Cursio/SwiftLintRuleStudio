//
//  PathPatternCheck.swift
//  SwiftLintRuleStudio
//
//  Telling whether the regexes in a rule's settings match a file's path in a workspace as they match its copy's.
//

import Foundation

/// Compares what path regexes match in a workspace and in its mirror.
nonisolated struct PathPatternCheck: Sendable {
    /// A path SwiftLint has for a real file, and one it has for the copy.
    private struct Pair {
        let path: String
        let copyPath: String
    }

    let patterns: [(here: RulePathPatterns, inMirror: RulePathPatterns)]
    /// The workspace's real path.
    let workspaceRoot: String
    /// The path it is open at, which may go through a link. SwiftLint has the files by it if nothing is excluded.
    let openedAt: String
    /// The lint root in the mirror.
    let root: URL
    let mapping: MirrorPathMapping
    /// Whether only files with a command that turns rules off matter.
    let countsCommandsOnly: Bool
    let outsideEntryLimit: Int

    /// Throws where some regex matches differently. Returns the files SwiftLint lints in the workspace, by the paths
    /// it has for them, or nil when that can't be told; `lintedFiles` are those if they are known by now.
    @concurrent
    func run(walk: SwiftLintFileWalk, lintedFiles: Set<String>?) async throws -> Set<String>? {
        var files = lintedFiles
        if files == nil, case .finds(let found) = try walk.run(outsideEntryLimit: outsideEntryLimit) {
            files = Set(found.files)
        }
        let matchers = patterns.map { ($0.here, $0.here.makeMatcher(), $0.inMirror.makeMatcher()) }
        for pair in try pairs(lintedFiles: files) {
            try Task.checkCancellation()
            guard let (pattern, _, _) = matchers.first(where: { pattern, matches, matchesCopy in
                matches(pair.path) != matchesCopy(pair.copyPath) && isBelow(pattern.folder, pair.copyPath)
                    && (!countsCommandsOnly || hasCommand(pair.path, turningOff: pattern.ruleId))
            }) else { continue }
            let real = realPath(pair.path)
            let file = MirrorRegions.isInside(real, workspaceRoot)
                ? String(real.dropFirst(workspaceRoot.count + 1)) : real
            throw MirrorUnsupportedSetupError(
                reason: "SwiftLint matches \(pattern.name) against the whole path of a file, and for \(file) that "
                    + "comes out differently in a copy of the workspace."
            )
        }
        return files
    }

    /// Whether the config for the folder `folder` in the mirror may be for the copy at `path`.
    private func isBelow(_ folder: String?, _ path: String) -> Bool {
        guard let folder, !MirrorRegions.isInside(MirrorPaths.unprivate(path), folder) else { return true }
        let real = StoredSpelling.realPath(of: URL(fileURLWithPath: path)) ?? path
        return MirrorRegions.isInside(MirrorPaths.unprivate(real), folder)
    }

    /// Whether the file at `path` may have a command that turns off `ruleId`.
    private func hasCommand(_ path: String, turningOff ruleId: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: path) else { return true }
        return String(bytes: data, encoding: .utf8)?.split(whereSeparator: \.isNewline).contains { line in
            line.contains("swiftlint:disable")
                && [ruleId, RuleLists.customRulesId, "all"].contains { line.contains($0) }
        } ?? true
    }

    /// `path`, one SwiftLint has for a file, from the workspace's real path if it is in there by the one it is open at.
    private func realPath(_ path: String) -> String {
        openedAt != workspaceRoot && path.hasPrefix(openedAt + "/")
            ? workspaceRoot + path.dropFirst(openedAt.count) : path
    }

    /// The paths of the files SwiftLint lints, and of their copies. Where that can't be told, those of every file in
    /// the mirror.
    private func pairs(lintedFiles: Set<String>?) throws -> [Pair] {
        guard let lintedFiles, let copies = try lintedCopies() else { return try storedPairs(lintedFiles) }
        let originals = copies.reduce(into: [String: [String]]()) { originals, copy in
            originals[SwiftLintFileWalk.key(mapping.originalPath(of: copy) ?? copy), default: []].append(copy)
        }
        let files = Dictionary(grouping: lintedFiles) { SwiftLintFileWalk.key(realPath($0)) }
        guard Set(originals.keys) == Set(files.keys) else { return try storedPairs(lintedFiles) }
        return files.flatMap { key, paths in
            paths.flatMap { path in (originals[key] ?? []).map { Pair(path: path, copyPath: $0) } }
        }
    }

    /// The files SwiftLint lints in the mirror, by the paths it has for them; nil when that can't be told.
    private func lintedCopies() throws -> [String]? {
        let config = root.appendingPathComponent(ConfigTreeDiscovery.configFileName)
        guard case .finds(let found) = try MirrorScope.walk(ofMirrorAt: root, rootConfig: config)
            .run(outsideEntryLimit: outsideEntryLimit) else { return nil }
        return found.files
    }

    private func storedPairs(_ lintedFiles: Set<String>?) throws -> [Pair] {
        var pairs: [Pair] = []
        let listed = FileManager.default.enumerator(atPath: mapping.container.path)
        while let entry = listed?.nextObject() as? String {
            try Task.checkCancellation()
            guard entry.hasSuffix(".swift") else { continue }
            let copy = MirrorPaths.unprivate(mapping.container.path + "/" + entry)
            guard let original = mapping.originalPath(of: copy) else { continue }
            pairs += storedPairs(original, copy: copy, lintedFiles: lintedFiles)
        }
        return pairs
    }

    /// The paths SwiftLint may have for the real file at `original`, each with those it then has for its `copy`.
    private func storedPairs(_ original: String, copy: String, lintedFiles: Set<String>?) -> [Pair] {
        let hidden = "/private"
        guard MirrorPaths.hasTwoSpellings(original) else {
            let copies = MirrorPaths.hasTwoSpellings(copy) ? [copy, hidden + copy] : [copy]
            let opened = openedAt != workspaceRoot && original.hasPrefix(workspaceRoot + "/")
                ? [openedAt + original.dropFirst(workspaceRoot.count)] : []
            return ([original] + opened).flatMap { path in copies.map { Pair(path: path, copyPath: $0) } }
        }
        return [original, hidden + original].filter { lintedFiles?.contains($0) ?? true }.map { path in
            let isHidden = path != original && MirrorPaths.hasTwoSpellings(copy)
            return Pair(path: path, copyPath: isHidden ? hidden + copy : copy)
        }
    }
}
