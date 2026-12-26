import FilenameMatcher
import Foundation
import SwiftLintFramework

/// Retraces the walk SwiftLint makes to find the files to lint, and refuses one that never ends.
///
/// With `excluded` set, SwiftLint collects files folder by folder (`FileManager.collectFiles`):
/// it resolves each link it meets and walks the folder behind it, keeping no record of where it
/// has been. A link back into a folder holding it is walked again and again, until the stack
/// overflows — which, in-process, is the app. Without `excluded` it lists files with
/// `subpaths(atPath:)`, which doesn't follow links, so there is nothing to check.
///
/// What SwiftLint walks next depends only on the path of the folder it is walking, so the check
/// walks the same paths the same way — the same directory listing, the same link resolution,
/// SwiftLint's own exclusion matching — and stops at the first that leads back to one it is
/// still walking. The Rule Audit's mirror refuses the same loops (`MirrorLinkDiscovery`).
enum SymlinkLoopCheck {
    /// Throws ``SymlinkLoopError`` when linting `workspacePath` with `configuration` would walk
    /// a folder link round for ever.
    static func check(_ configuration: Configuration, workspacePath: URL) throws {
        guard !configuration.excludedPaths.isEmpty else { return }
        let excluded = configuration.excludedPaths.map(\.path)
        let starts = starts(of: configuration, workspacePath: workspacePath)
        guard let loop = firstLoop(from: starts, excluding: excluded) else { return }

        // Sorted, so the reason doesn't depend on the order the folders are listed in.
        let named = loop.first(where: \.leadsToItsHolder).map { [$0] } ?? loop.sorted { $0.url.path < $1.url.path }
        throw SymlinkLoopError(
            links: named.map { relativePath(of: $0.url, in: workspacePath) },
            exclusion: exclusion(for: named, from: starts, excluding: excluded, workspacePath: workspacePath)
        )
    }

    // MARK: - Where the walks start

    /// A folder SwiftLint starts a walk from. It never matches that folder against `excluded`.
    private struct Start {
        let folder: URL
        var ignoresExclusions = false
    }

    private static func starts(of configuration: Configuration, workspacePath: URL) -> [Start] {
        guard !configuration.includedPaths.isEmpty else { return [Start(folder: workspacePath)] }
        return configuration.includedPaths.map { path in
            // SwiftLint expands a glob and walks each match. Walking from the folder above
            // the first wildcard, ignoring exclusions, walks every folder those walks do and
            // more, so it may refuse a loop SwiftLint never reaches but misses none.
            if let prefix = globPrefix(of: path) {
                return Start(folder: prefix, ignoresExclusions: true)
            }
            // A file, or nothing, lists no entries: SwiftLint walks it to no effect.
            return Start(folder: path)
        }
    }

    // MARK: - Finding a loop

    /// The links on the first loop the walks from `starts` run into.
    private static func firstLoop(from starts: [Start], excluding patterns: [String]) -> [FollowedLink]? {
        var walk = Walk(listing: FolderListing(excluding: patterns))
        var unexcluded = Walk(listing: FolderListing(excluding: []))
        for start in starts {
            let loop = start.ignoresExclusions ? unexcluded.loop(from: start.folder) : walk.loop(from: start.folder)
            if let loop { return loop }
        }
        return nil
    }

    // MARK: - Finding an exclusion that works

    /// An entry to add to `excluded` so that SwiftLint no longer follows one of `links`, each of
    /// which closes the loop. Every candidate is tried on the walk before it is suggested: what
    /// `excluded` skips depends on how SwiftLint comes to spell a path, and it never skips the
    /// folder a walk starts from. A link still followed means the loop is still there, or that
    /// SwiftLint lints, through the link, files the user meant to leave out.
    private static func exclusion(
        for links: [FollowedLink],
        from starts: [Start],
        excluding patterns: [String],
        workspacePath: URL
    ) -> SymlinkLoopError.Exclusion? {
        func works(_ entry: String, for link: FollowedLink) -> Bool {
            // The two steps SwiftLint takes from an entry to its pattern. The first can drop a
            // leading `/private`; the second puts back the workspace's. Both start in the folder it runs in.
            let pattern = entry.url(relativeTo: URL.cwd).relative(to: URL.cwd).path
            // Excluding what `included` names, or a folder holding it, leaves out what was asked for.
            guard !starts.contains(where: { holds(pattern, $0.folder.path) }) else { return false }
            return !follows(link, from: starts, excluding: patterns + [pattern])
        }

        let candidates = links.map { (link: $0, entry: relativePath(of: $0.url, in: workspacePath)) }
        if let found = candidates.first(where: { works($0.entry, for: $0.link) }) {
            return .link(found.entry)
        }
        for (link, entry) in candidates {
            guard let slash = entry.lastIndex(where: { $0 == "/" }), slash != entry.startIndex else { continue }
            let folder = String(entry[..<slash])
            if works(folder, for: link) {
                return .folder(folder, holding: entry)
            }
        }
        return nil
    }

    /// Whether the walks from `starts` follow `link`.
    private static func follows(_ link: FollowedLink, from starts: [Start], excluding patterns: [String]) -> Bool {
        let excluding = FolderListing(excluding: patterns)
        let unexcluded = FolderListing(excluding: [])
        return starts.contains { start in
            let listing = start.ignoresExclusions ? unexcluded : excluding
            var pending = [start.folder]
            var walked: Set<String> = []
            while let folder = pending.popLast() {
                guard walked.insert(folder.path).inserted else { continue }
                for subfolder in listing.subfolders(of: folder) {
                    if subfolder.link?.path == link.url.path { return true }
                    pending.append(subfolder.url)
                }
            }
            return false
        }
    }

    // MARK: - Paths

    /// Whether `folder` is `path` or holds it, however either spells `/private`.
    private static func holds(_ folder: String, _ path: String) -> Bool {
        let holder = withoutPrivatePrefix(folder) ?? folder
        let held = withoutPrivatePrefix(path) ?? path
        return held == holder || held.hasPrefix(holder == "/" ? holder : holder + "/")
    }

    /// `path` with the `/private` in front of it dropped, when it has one.
    private static func withoutPrivatePrefix(_ path: String) -> String? {
        path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : nil
    }

    private static func relativePath(of link: URL, in workspacePath: URL) -> String {
        let path = link.path
        for root in [workspacePath.standardizedFileURL.path, workspacePath.resolvingSymlinksInPath().path]
        where path.hasPrefix(root + "/") {
            return String(path.dropFirst(root.count + 1))
        }
        return path
    }

    /// SwiftLint's `Glob.createFilenameMatchers(pattern:)`.
    private static func filenameMatchers(pattern: String) -> [FilenameMatcher] {
        if pattern.hasSuffix(".swift") || pattern.hasSuffix("/**") {
            return [FilenameMatcher(pattern: pattern)]
        }
        if pattern.hasSuffix("/") {
            return [FilenameMatcher(pattern: pattern + "**")]
        }
        return [FilenameMatcher(pattern: pattern), FilenameMatcher(pattern: pattern + "/**")]
    }

    /// The folder above the first wildcard in `path`, when it has one.
    private static func globPrefix(of path: URL) -> URL? {
        let wildcards = CharacterSet(charactersIn: "*?[]")
        let components = path.pathComponents
        guard let first = components.firstIndex(where: { $0.rangeOfCharacter(from: wildcards) != nil }) else {
            return nil
        }
        // The first component is `/`, which holds no wildcard.
        return URL(fileURLWithPath: "/" + components[1..<first].joined(separator: "/"), isDirectory: true)
    }

    // MARK: - The walk

    /// A folder link on the way round a loop.
    private struct FollowedLink {
        let url: URL
        /// The folder it leads into.
        let target: String

        var leadsToItsHolder: Bool { holds(target, url.path) }
    }

    /// Lists a folder as SwiftLint's `collectFiles(atPath:excluder:)` does.
    private struct FolderListing {
        private static let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        private static let options: FileManager.DirectoryEnumerationOptions = [
            .skipsPackageDescendants,
            .skipsSubdirectoryDescendants,
        ]

        private let matchers: [FilenameMatcher]

        init(excluding patterns: [String]) {
            matchers = patterns.flatMap { filenameMatchers(pattern: $0) }
        }

        /// The folders SwiftLint walks from `folder`, each with the link that leads to it, if one does.
        func subfolders(of folder: URL) -> [(url: URL, link: URL?)] {
            guard let enumerator = FileManager.default.enumerator(
                at: folder,
                includingPropertiesForKeys: Array(Self.keys),
                options: Self.options
            ) else { return [] }
            var subfolders: [(url: URL, link: URL?)] = []
            for case var element as URL in enumerator {
                var values = try? element.resourceValues(forKeys: Self.keys)
                var link: URL?
                if values?.isSymbolicLink == true {
                    element = element.standardizedFileURL
                    if excludes(element) { continue }
                    link = element
                    element.resolveSymlinksInPath()
                    values = try? element.resourceValues(forKeys: Self.keys)
                }
                if values?.isRegularFile != true, values != nil, !excludes(element) {
                    subfolders.append((element, link))
                }
            }
            return subfolders
        }

        /// SwiftLint's `Excluder.excludes(path:)` for `.matching`: a path under `/private` also
        /// matches with that prefix dropped.
        private func excludes(_ url: URL) -> Bool {
            let path = url.path
            let stripped = withoutPrivatePrefix(path)
            return matchers.contains { matcher in
                matcher.match(filename: path) || stripped.map { matcher.match(filename: $0) } == true
            }
        }
    }

    /// A walk that stops at the first loop.
    private struct Walk {
        let listing: FolderListing
        /// The folders being walked, each with the link that led into it, if one did.
        private var walking: [(path: String, link: URL?)] = []
        private var walked: Set<String> = []

        init(listing: FolderListing) {
            self.listing = listing
        }

        /// The links on the first loop at or below `folder`, entered through `link` when one led
        /// here. There is at least one: plain subfolders only go down.
        mutating func loop(from folder: URL, through link: URL? = nil) -> [FollowedLink]? {
            let path = folder.path
            if let start = walking.firstIndex(where: { $0.path == path }) {
                // The link that led into `walking[start]` the first time is how the walk got to
                // the loop. The one that leads back there now is on it.
                return (walking[(start + 1)...] + [(path, link)]).compactMap { step in
                    step.link.map { FollowedLink(url: $0, target: step.path) }
                }
            }
            guard walked.insert(path).inserted else { return nil }
            walking.append((path, link))
            defer { walking.removeLast() }

            for subfolder in listing.subfolders(of: folder) {
                if let loop = loop(from: subfolder.url, through: subfolder.link) { return loop }
            }
            return nil
        }
    }
}
