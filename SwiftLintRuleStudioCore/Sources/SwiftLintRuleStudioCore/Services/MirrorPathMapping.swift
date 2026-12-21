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
    private let folders: [(spellings: [String], original: String)]

    /// `folders`' mirrors, inside the container at `container` as it is now, which stands for the
    /// folder at `anchor`.
    init(container: URL, folders: [WorkspaceMirrorPlan.ExternalFolder], anchor: String? = nil) {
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
}
