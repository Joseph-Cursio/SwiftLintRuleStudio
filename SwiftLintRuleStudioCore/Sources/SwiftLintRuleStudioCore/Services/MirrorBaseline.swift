//
//  MirrorBaseline.swift
//  SwiftLintRuleStudio
//
//  A config's `baseline`, copied into the mirror so it filters there as it does in the workspace.
//

import Foundation

/// Copies a `baseline:` file into the mirror, with its file keys pointing where the mirror's
/// files are.
///
/// SwiftLint keys a baseline's violations by the file's path with the working directory taken
/// out: relative for a file in the workspace, which matches in the mirror as it is, but the
/// whole path, less its leading `/`, for one outside it — a folder a link or an `included` entry
/// reaches, whose copy in the mirror has another path. (Under `/private` SwiftLint may spell a
/// file in the workspace that way too.) Left as written, those violations would come back.
///
/// That path is the one SwiftLint reached the file by, which may go through a link or be in another case
/// than on disk (`../KIT`), and then lies in no folder the mirror has a copy of. It lies in the folder the
/// mirror's container stands for all the same, and SwiftLint reaches the copy by the same path there.
///
/// SwiftLint matches keys as they are spelled, so one of a file that `included` has since come to name another
/// way covers nothing. It is moved as it is spelled, then: a link in it isn't followed, and one under
/// `/private`, which SwiftLint spells with or without that prefix depending on how it reached the file, keeps
/// or lacks it. Only a file from elsewhere with its copy there has a key for each. A copy elsewhere of a file from
/// there has one path, and takes only the keys with the path SwiftLint has for the file (see ``Moves``).
nonisolated enum MirrorBaseline {
    /// A real folder and where its copy is now.
    struct Place {
        /// Without the `/private` macOS hides, and empty for `/`.
        private let real: String
        /// So too; or nil for the workspace itself, whose files SwiftLint keys relative to the lint root in
        /// the mirror.
        let mirror: String?
        /// The lint root in the mirror, for the workspace.
        let lintRoot: String?

        /// Whether SwiftLint has two paths for what is in the folder.
        var hasTwoSpellings: Bool { MirrorPaths.hasTwoSpellings(real + "/") }

        /// All absolute; no `mirror` for the workspace.
        init(real: String, mirror: String?, lintRoot: String? = nil) {
            self.lintRoot = lintRoot.map(MirrorPaths.unprivate)
            self.real = real == "/" ? "" : MirrorPaths.unprivate(real)
            self.mirror = mirror.map(MirrorPaths.unprivate)
        }

        /// What follows the folder in the absolute `path`, from the slash on; nil when it isn't in there.
        func rest(of path: String) -> Substring? {
            let plain = MirrorPaths.unprivate(path)
            return plain.hasPrefix(real + "/") ? plain.dropFirst(real.count) : nil
        }
    }

    /// The name the copy of a baseline gets beside the config that names it.
    static func copyName(index: Int) -> String {
        ".swiftlint-rule-studio-baseline-\(index).json"
    }

    /// Writes `baseline`, its keys moved as `moves` has them, beside `config` as `copyName(index:)`, and
    /// returns that name — or nil when there is no baseline to copy.
    static func write(_ baseline: URL, besideConfigAt config: URL, index: Int, moves: Moves) throws -> String? {
        guard let data = try? Data(contentsOf: baseline),
              let entries = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        try moves.check(entries, from: baseline)
        let moved = entries.flatMap { entry -> [[String: Any]] in
            guard let key = key(of: entry), let keys = moves.keys(for: key) else { return [entry] }
            return keys.map { setting($0, as: entry) }
        }
        let name = copyName(index: index)
        try JSONSerialization.data(withJSONObject: moved)
            .write(to: config.deletingLastPathComponent().appendingPathComponent(name))
        return name
    }

    /// The key of the file the baseline's `entry` is for.
    static func key(of entry: [String: Any]) -> String? {
        let violation = entry["violation"] as? [String: Any]
        return (violation?["location"] as? [String: Any])?["file"] as? String
    }

    /// The baseline's `entry` for the file with `key` instead.
    static func setting(_ key: String, as entry: [String: Any]) -> [String: Any] {
        var violation = entry["violation"] as? [String: Any] ?? [:]
        var location = violation["location"] as? [String: Any] ?? [:]
        location["file"] = key
        violation["location"] = location
        return entry.merging(["violation": violation]) { $1 }
    }

    /// The keys `key` may have in the mirror, when it names a file in one of `places` by its whole path;
    /// nil when it doesn't. One such folder may lie in another, and each copy may hold just some of its
    /// files, so there are keys for every copy: one that doesn't hold the file has nothing to filter.
    ///
    /// `key` is among them, as it may be relative after all: in `/`, every key looks like a whole path.
    static func move(_ key: String, to places: [Place]) -> [String]? {
        let path = path(of: key)
        if let workspace = places.first(where: { $0.mirror == nil }), let rest = workspace.rest(of: path) {
            // SwiftLint takes a relative key for the path without the `/private` this one has.
            if path != MirrorPaths.unprivate(path), let lintRoot = workspace.lintRoot {
                return ["private" + lintRoot + rest]
            }
            return [String(rest.dropFirst())]
        }
        let keys = places.flatMap { place -> [String] in
            guard let mirror = place.mirror, let rest = place.rest(of: path) else { return [] }
            return spellings(of: mirror + rest, movedFrom: path).map { String($0.dropFirst()) }
        }
        return keys.isEmpty ? nil : unique([key] + keys)
    }

    /// The path `key` stands for if it is a whole one. An older SwiftLint left the slash it starts with, and one with
    /// that SwiftLint takes for the path without `/private`.
    static func path(of key: String) -> String { key.hasPrefix("/") ? MirrorPaths.unprivate(key) : "/" + key }

    /// How SwiftLint may spell `copy`, the path in the mirror of the file it spells `path`: with `/private` or
    /// not, as it does that one, where macOS hides it for both.
    private static func spellings(of copy: String, movedFrom path: String) -> [String] {
        guard MirrorPaths.hasTwoSpellings(copy) else { return [copy] }
        let hidden = "/private" + copy
        guard MirrorPaths.hasTwoSpellings(path) else { return [copy, hidden] }
        return [path == MirrorPaths.unprivate(path) ? copy : hidden]
    }

    private static func unique(_ paths: [String]) -> [String] {
        paths.reduce(into: []) { unique, path in
            if !unique.contains(path) { unique.append(path) }
        }
    }
}
