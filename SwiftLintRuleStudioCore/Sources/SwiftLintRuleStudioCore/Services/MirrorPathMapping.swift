//
//  MirrorPathMapping.swift
//  SwiftLintRuleStudio
//
//  Puts a path SwiftLint reports in a mirrored outside folder back at the real one.
//

import Foundation

/// Where the mirror's copies of folders outside the workspace really are, so a path SwiftLint
/// reports in one can be put back at the real one. A value, so it can travel off the main actor
/// with the lint output it maps.
///
/// The container stands for a folder holding the workspace, so a path in it but in no such copy is
/// put back below that folder as SwiftLint spells it: in another case than the folder
/// (`../SHARED`), or through a link the mirror recreates.
nonisolated struct MirrorPathMapping: Sendable {
    /// The mirror's container as it is now.
    let container: URL
    private let folders: [(spellings: [String], original: String)]
    private let repeatedFiles: RepeatedFiles

    /// Files outside the workspace that SwiftLint may lint more than once, as ``SwiftLintFileWalk/key(_:)`` spells
    /// them.
    struct RepeatedFiles: Sendable, Equatable {
        /// Those it lints twice, though it lints their copies once, and finds the same in both times.
        var lintedTwice: Set<String> = []
        /// Those an `included` entry names with a `/` at the end. It lints such a file once more for that, in the
        /// workspace and in the mirror.
        var namedAsFolder: Set<String> = []
    }

    /// `folders`' mirrors, inside the container at `container` as it is now, which stands for the
    /// folder at `anchor`.
    init(
        container: URL,
        folders: [WorkspaceMirrorPlan.ExternalFolder],
        anchor: String? = nil,
        repeatedFiles: RepeatedFiles = .init()
    ) {
        self.container = container
        self.repeatedFiles = repeatedFiles
        // The longest path first: a folder holding the workspace may be the container itself, and the outside
        // copies are in that too.
        let longestFirst = folders.sorted { $0.path.count > $1.path.count }
        let copies = longestFirst.map { (container.appendingPathComponent($0.path), $0.original.path) }
            + (anchor.map { [(container, $0 == "/" ? "" : $0)] } ?? [])
        self.folders = copies.map { mirror, original in
            // SwiftLint reports a path under a firmlink such as `/var` either way.
            ([mirror.path, mirror.resolvingSymlinksInPath().path, "/private" + mirror.path], original)
        }
    }

    /// The real path of a file reported at `path`, or nil when `path` isn't in the mirror.
    func originalPath(of path: String) -> String? {
        for folder in folders {
            if let base = folder.spellings.first(where: { path.hasPrefix($0 + "/") }) {
                return folder.original + path.dropFirst(base.count)
            }
        }
        return nil
    }

    /// The real files that `reported`, the files SwiftLint lints in the mirror, stand for: for each its own, as
    /// many times as SwiftLint lints that because of it. One not in the mirror stands for itself.
    ///
    /// SwiftLint lints a file in `/tmp`, `/var` or `/etc` twice when it reaches it with `/private` and without, and
    /// one anywhere else once. The mirror is there only when the workspace is, so it has two such paths for a file
    /// from elsewhere, one of which stands for nothing, and one path for a file that may have two.
    func originals(of reported: some Sequence<String>) -> [String: [String]] {
        var taken: Set<String> = []
        // The path without `/private` goes first: by that one SwiftLint gives the copy the file's own configuration.
        let (hidden, plain) = Set(reported).reduce(into: ([String](), [String]())) { paths, path in
            if path.hasPrefix("/private/") { paths.0.append(path) } else { paths.1.append(path) }
        }
        return (plain + hidden).reduce(into: [:]) { originals, path in
            guard let original = originalPath(of: path) else {
                originals[path] = [path]
                return
            }
            let key = SwiftLintFileWalk.key(original)
            if repeatedFiles.namedAsFolder.contains(key) {
                originals[path] = [original]
            } else if MirrorPaths.hasTwoSpellings(original) {
                originals[path] = repeatedFiles.lintedTwice.contains(key) ? [original, original] : [original]
            } else {
                originals[path] = taken.insert(MirrorPaths.unprivate(path)).inserted ? [original] : []
            }
        }
    }
}
