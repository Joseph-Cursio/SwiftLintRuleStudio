//
//  SwiftLintFileWalk.swift
//  SwiftLintRuleStudio
//
//  Retraces the walk SwiftLint makes to find the files to lint, to tell a symlink it follows
//  round for ever from one it doesn't.
//

import Foundation

/// The walk `swiftlint lint <workspace>`, run in the workspace, makes: SwiftLint 0.65.1's
/// `Configuration.lintablePaths` and `FileManager.filesToLint`, over the same files with the same
/// calls.
///
/// ``MirrorLinkDiscovery`` decides most workspaces without it, from what the configs say, and
/// counts only on exclusions SwiftLint surely applies. Where that isn't enough to allow a link
/// that loops, this says what SwiftLint does: it matches exactly as SwiftLint does, the slips
/// included, and walks each folder by the path SwiftLint gets for it. What SwiftLint walks next
/// depends only on that path, so coming back to one it is still walking means it never stops.
///
/// A later SwiftLint reads a path with an emoji or an accent in it differently (see
/// ``SwiftLintFilenameMatcher/Counting``), so the walk is made both ways, and counts only when
/// both find the same files.
nonisolated struct SwiftLintFileWalk: Sendable {
    /// One config's `included` and `excluded`, as written but for the environment variables the app has,
    /// filled in (see ``ConfigPathVariables``).
    struct Config: Sendable {
        /// The config's file; nil for the root config, read as `.swiftlint.yml` in the workspace.
        let file: URL?
        let included: [String]
        let excluded: [String]
    }

    struct Found: Sendable {
        /// The files SwiftLint lints. One it reaches under two spellings is here twice, as it
        /// lints it twice.
        let files: [String]
        /// The links to folders it goes through, each as ``key(_:)`` spells it.
        let followedLinks: Set<String>
    }

    /// Why what SwiftLint does can't be told.
    enum Doubt: Sendable {
        /// A config holds something this can't read as SwiftLint does.
        case configuration
        /// A path or a pattern holds something SwiftLint's matcher miscounts, and what becomes of
        /// it can't be told, or depends on the SwiftLint installed.
        case matching
        /// The folders outside the workspace hold more entries than the limit.
        case size
    }

    enum Outcome: Sendable {
        case finds(Found)
        /// It comes back, through `link`, to a folder it is still walking, in one SwiftLint or all.
        case neverEnds(link: String?)
        case undecided(Doubt)
    }

    /// As the app hands it to SwiftLint.
    let workspace: URL
    /// The root config and those it pulls in, from the furthest parent to the last child.
    let configs: [Config]
    /// Whether ``configs`` is surely all SwiftLint reads, as it reads it.
    let isComplete: Bool

    /// What becomes of the walk; it is undecided once it meets more than `limit` entries in the
    /// folders outside the workspace. With `skippedLinks`, spelled by ``key(_:)``, what would if
    /// those links weren't there.
    func run(
        outsideEntryLimit limit: Int = MirrorLinkDiscovery.outsideEntryLimit,
        skipping skippedLinks: Set<String> = []
    ) throws -> Outcome {
        guard isComplete, let real = realpath(workspace.path, nil) else { return .undecided(.configuration) }
        defer { free(real) }
        let workingDirectory = URL(filePath: String(cString: real), directoryHint: .isDirectory)
        guard let paths = paths(workingDirectory: workingDirectory) else { return .undecided(.configuration) }
        let starts = paths.included.isEmpty
            ? [URL(filePath: workspace.path)]
            : paths.included.flatMap { SwiftLintPaths.resolveGlob($0, workingDirectory: workingDirectory) }

        guard !paths.excluded.isEmpty else {
            return try list(starts, workspace: Self.key(workingDirectory.path), limit: limit)
        }

        var walks: [Walker] = []
        var endless: [String?] = []
        for counting in SwiftLintFilenameMatcher.Counting.allCases {
            let matchers = paths.excluded.flatMap {
                SwiftLintFilenameMatcher.matchers(forExcluded: $0.path, counting: counting)
            }
            guard !matchers.contains(where: { $0 == nil }) else { return .undecided(.matching) }
            var walker = Walker(
                matchers: matchers.compactMap(\.self),
                workspace: Self.key(workingDirectory.path),
                skippedLinks: skippedLinks,
                limit: limit
            )
            do {
                try walker.collect(from: starts)
                walks.append(walker)
            } catch Stop.neverEnds(let last) {
                endless.append(last)
            } catch Stop.undecided(let doubt) {
                return .undecided(doubt)
            }
        }
        if let link = endless.first { return .neverEnds(link: link) }
        guard let files = walks.first?.files, walks.allSatisfy({ $0.files == files }) else {
            return .undecided(.matching)
        }
        let followedLinks = walks.reduce(into: Set<String>()) { $0.formUnion($1.followedLinks) }
        return .finds(Found(files: files.map(\.path), followedLinks: followedLinks))
    }

    /// `path` as one spelling: without the `/private` SwiftLint drops from some paths, and with
    /// accents composed.
    static func key(_ path: String) -> String {
        (path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : path)
            .precomposedStringWithCanonicalMapping
    }

    // MARK: - Paths

    /// An `included` or `excluded` entry the merged configuration keeps.
    struct Entry: Sendable {
        /// Which of ``SwiftLintFileWalk/configs`` it is from.
        let config: Int
        /// Which of that config's `included` or `excluded` entries it is.
        let index: Int
        /// Where SwiftLint takes it to lead, an environment variable the app hasn't left as written.
        let url: URL
        /// Whether it names such a variable. `PWD` the app sets to the workspace.
        let hasVariable: Bool
    }

    /// The entries the merged configuration keeps: a config's `excluded` entries drop the same paths
    /// from what the configs before it include, and its `included` entries from what they exclude.
    /// The same path is one SwiftLint spells the same, so in `/tmp` and `/var` an entry of the first
    /// config is another's only where that one keeps its `/private`, and `Sources/` isn't `Sources`.
    func mergedEntries() -> (included: [Entry], excluded: [Entry]) {
        guard let real = realpath(workspace.path, nil) else { return ([], []) }
        defer { free(real) }
        return mergedEntries(workingDirectory: URL(filePath: String(cString: real), directoryHint: .isDirectory))
    }

    /// What the merged configuration includes and excludes, or nil when that can't be told.
    private func paths(workingDirectory: URL) -> (included: [URL], excluded: [URL])? {
        let (included, excluded) = mergedEntries(workingDirectory: workingDirectory)
        guard !(included + excluded).contains(where: \.hasVariable) else { return nil }
        return (included.map(\.url), excluded.map(\.url))
    }

    /// `FileGraph.merged` and `Configuration.merged(withChild:)`.
    private func mergedEntries(workingDirectory: URL) -> (included: [Entry], excluded: [Entry]) {
        var included: [Entry] = []
        var excluded: [Entry] = []
        for (index, config) in configs.enumerated() {
            let file = config.file.map {
                SwiftLintPaths.url($0.path, relativeTo: workingDirectory, directoryHint: .notDirectory)
            } ?? SwiftLintPaths.url(ConfigTreeDiscovery.configFileName, relativeTo: workingDirectory)
            let folder = SwiftLintPaths.folder(ofConfigAt: file, workingDirectory: workingDirectory)
            func entries(_ written: [String]) -> [Entry] {
                written.enumerated().map { position, entry in
                    let expanded = entry.replacingOccurrences(of: "${PWD}", with: workspace.path)
                    let url = SwiftLintPaths.url(expanded, relativeTo: folder)
                    return Entry(
                        config: index,
                        index: position,
                        // Only the first is spelled again as the working directory is, `/private` included.
                        url: index == 0 ? SwiftLintPaths.rebase(url, onto: workingDirectory) : url,
                        hasVariable: expanded.contains("${")
                    )
                }
            }
            let ownIncluded = entries(config.included)
            let ownExcluded = entries(config.excluded)
            included = Self.dropping(ownExcluded, from: included) + ownIncluded
            excluded = Self.dropping(ownIncluded, from: excluded) + ownExcluded
        }
        return (included, excluded)
    }

    private static func dropping(_ dropped: [Entry], from entries: [Entry]) -> [Entry] {
        let urls = Set(dropped.map(\.url))
        return entries.filter { !urls.contains($0.url) }
    }

    // MARK: - Walking

    /// What SwiftLint lints at and below `starts` when nothing is excluded: it lists each with
    /// `subpaths(atPath:)`, which goes into no link but the one a start may be.
    private func list(_ starts: [URL], workspace: String, limit: Int) throws -> Outcome {
        var files: Set<URL> = []
        var outsideEntries = 0
        for start in starts {
            guard !SwiftLintPaths.isSwiftFile(start) else {
                files.insert(start)
                continue
            }
            let folder = start.resolvingSymlinksInPath()
            // Lists the same as `subpaths(atPath:)`, but one entry at a time.
            guard let listed = FileManager.default.enumerator(atPath: folder.path) else { continue }
            let isInside = MirrorRegions.isInside(Self.key(folder.path), workspace)
            for case let entry as String in listed {
                try Task.checkCancellation()
                outsideEntries += isInside ? 0 : 1
                guard outsideEntries <= limit else { return .undecided(.size) }
                guard entry.hasSuffix(".swift") else { continue }
                let file = SwiftLintPaths.url(entry, relativeTo: start)
                if SwiftLintPaths.isSwiftFile(file) { files.insert(file) }
            }
        }
        return .finds(Found(files: files.map(\.path), followedLinks: []))
    }

    /// Why a walk stops before it is done; see ``Outcome``.
    private enum Stop: Error {
        case neverEnds(link: String?)
        case undecided(Doubt)
    }

    /// An entry of a folder, or what the link there leads to.
    private struct Element {
        let url: URL
        let link: URL?
        let isFile: Bool
    }

    private struct Walker {
        private static let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]

        let matchers: [SwiftLintFilenameMatcher]
        /// See ``SwiftLintFileWalk/key(_:)``.
        let workspace: String
        let skippedLinks: Set<String>
        let limit: Int
        private(set) var files: Set<URL> = []
        private(set) var followedLinks: Set<String> = []
        private var walking: Set<URL> = []
        private var walked: Set<URL> = []
        private var outsideEntries = 0

        init(matchers: [SwiftLintFilenameMatcher], workspace: String, skippedLinks: Set<String>, limit: Int) {
            self.matchers = matchers
            self.workspace = workspace
            self.skippedLinks = skippedLinks
            self.limit = limit
        }

        /// Collects the files at and below `starts`: SwiftLint's `filesToLint(inPath:excluder:)`.
        mutating func collect(from starts: [URL]) throws {
            for start in starts {
                guard SwiftLintPaths.isSwiftFile(start) else {
                    try walk(start, through: nil)
                    continue
                }
                if try !excludes(start) { files.insert(start) }
            }
        }

        /// SwiftLint's `collectFiles(atPath:excluder:)`, each folder once; `lastLink` is the last
        /// one it went through on the way.
        private mutating func walk(_ folder: URL, through lastLink: URL?) throws {
            try Task.checkCancellation()
            guard !walking.contains(folder) else { throw Stop.neverEnds(link: lastLink?.path) }
            guard walked.insert(folder).inserted else { return }
            walking.insert(folder)
            defer { walking.remove(folder) }

            let isOutside = !MirrorRegions.isInside(SwiftLintFileWalk.key(folder.path), workspace)
            guard let listed = FileManager.default.enumerator(
                at: folder,
                includingPropertiesForKeys: Array(Self.keys),
                options: [.skipsPackageDescendants, .skipsSubdirectoryDescendants]
            ) else { return }
            var subfolders: [Element] = []
            for case let entry as URL in listed {
                outsideEntries += isOutside ? 1 : 0
                guard outsideEntries <= limit else { throw Stop.undecided(.size) }
                guard let element = try element(at: entry), try !excludes(element.url) else { continue }
                if element.isFile {
                    if element.url.pathExtension == "swift" { files.insert(element.url) }
                } else {
                    subfolders.append(element)
                    if let link = element.link { followedLinks.insert(SwiftLintFileWalk.key(link.path)) }
                }
            }
            for subfolder in subfolders {
                try walk(subfolder.url, through: subfolder.link ?? lastLink)
            }
        }

        /// What SwiftLint makes of the entry `entry` of a folder: itself, or what the link there
        /// leads to. Nil for a link it excludes, one leading nowhere, or one to skip.
        private func element(at entry: URL) throws -> Element? {
            guard let values = try? entry.resourceValues(forKeys: Self.keys) else { return nil }
            guard values.isSymbolicLink == true else {
                return Element(url: entry, link: nil, isFile: values.isRegularFile == true)
            }
            let link = entry.standardizedFileURL
            guard !skippedLinks.contains(SwiftLintFileWalk.key(link.path)), try !excludes(link) else { return nil }
            var target = link
            target.resolveSymlinksInPath()
            guard let targetValues = try? target.resourceValues(forKeys: Self.keys) else { return nil }
            return Element(url: target, link: link, isFile: targetValues.isRegularFile == true)
        }

        /// SwiftLint's `Excluder.excludes(path:)`: a path under `/private` also matches without it.
        private func excludes(_ url: URL) throws -> Bool {
            let path = url.path
            let spellings = path.hasPrefix("/private/") ? [path, String(path.dropFirst("/private".count))] : [path]
            return try matchers.contains { matcher in
                try spellings.contains { spelling in
                    let verdict = matcher.match(spelling)
                    guard verdict != .unknown else { throw Stop.undecided(.matching) }
                    return verdict == .matches
                }
            }
        }
    }
}
