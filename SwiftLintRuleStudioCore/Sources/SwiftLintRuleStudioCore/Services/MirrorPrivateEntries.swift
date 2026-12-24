//
//  MirrorPrivateEntries.swift
//  SwiftLintRuleStudio
//
//  What SwiftLint makes of `included` and `excluded` in a workspace under `/private`, where one path has
//  two spellings.
//

import Foundation

/// How SwiftLint reads each `included` and `excluded` entry of a workspace in `/tmp`, `/var` or `/etc`, which are
/// in `/private`, for the mirror to write one it reads the same.
///
/// SwiftLint drops the prefix from a path that leads to something, but not from a pattern or a path that
/// leads nowhere. It then puts the prefix on all the first config's paths, as the folder it runs in has it.
/// So an absolute entry there that keeps its own comes to start with `/private/private`, and one that leads to the
/// home folder with `/private/Users`: they match nothing. In any other config an entry that keeps it matches a file
/// SwiftLint finds by a path with the prefix, but not one a link leads to. Which entries of two configs name the
/// same path, and cancel out, depends on it too.
nonisolated struct MirrorPrivateEntries: Sendable {
    enum Exclusion: Equatable, Sendable {
        /// A later config includes the same path, so SwiftLint leaves this one out.
        case cancelled
        case matchesNothing
        /// It matches only paths with `/private`; `pattern` is without it where that names the same.
        case hidden(pattern: String)
        /// It reads as a relative entry does.
        case relative
    }

    enum Inclusion: Equatable, Sendable {
        /// A later config excludes the same path, so SwiftLint leaves this one out.
        case cancelled
        /// It leads nowhere for the `/private` it has, and so isn't the path a relative entry names.
        case leadsNowhere
        /// It reads as a relative entry does.
        case relative
    }

    /// An entry as written, its variables filled in, in one of the configs.
    struct Key: Hashable {
        /// Nil for the root config.
        let config: String?
        let entry: String
    }

    private var exclusions: [Key: Exclusion] = [:]
    private var inclusions: [Key: Inclusion] = [:]

    /// `merged` is what the merged configuration keeps of what `configs` hold.
    init(
        merged: (included: [SwiftLintFileWalk.Entry], excluded: [SwiftLintFileWalk.Entry]),
        of configs: [SwiftLintFileWalk.Config]
    ) {
        for config in configs {
            for entry in config.excluded { exclusions[Key(config: config.file?.path, entry: entry)] = .cancelled }
            for entry in config.included { inclusions[Key(config: config.file?.path, entry: entry)] = .cancelled }
        }
        for entry in merged.excluded {
            let config = configs[entry.config]
            exclusions[Key(config: config.file?.path, entry: config.excluded[entry.index])] = Self.exclusion(entry)
        }
        for entry in merged.included {
            let config = configs[entry.config]
            inclusions[Key(config: config.file?.path, entry: config.included[entry.index])] = Self.inclusion(entry)
        }
    }

    /// What SwiftLint makes of `entry`, an `excluded` entry the merged configuration keeps.
    static func exclusion(_ entry: SwiftLintFileWalk.Entry) -> Exclusion {
        guard let path = withoutPrivate(entry.url.path) else { return .relative }
        // Only `/tmp`, `/var` and `/etc` are the same folder with the prefix and without.
        let first = (path.split(separator: "/").first.map(String.init) ?? "").lowercased()
        let isEitherWay = first.isEmpty || MirrorLinkReach.hasGlob(first)
            || MirrorPaths.unprivate("/private/" + first) == "/" + first
        if entry.config == 0 { return isEitherWay ? .relative : .matchesNothing }
        return .hidden(pattern: isEitherWay ? path : "/private" + path)
    }

    /// What SwiftLint makes of `entry`, an `included` entry the merged configuration keeps.
    static func inclusion(_ entry: SwiftLintFileWalk.Entry) -> Inclusion {
        switch exclusion(entry) {
        case .matchesNothing:
            return .leadsNowhere

        case .hidden:
            let path = entry.url.path
            let isThere = MirrorLinkReach.hasGlob(path) || FileManager.default.fileExists(atPath: path)
            return isThere ? .relative : .leadsNowhere

        case .cancelled, .relative:
            return .relative
        }
    }

    /// What SwiftLint makes of `entry`, its variables filled in, from the `excluded` of the config at `config`,
    /// which is nil for the root config.
    func exclusion(_ entry: String, in config: URL?) -> Exclusion {
        exclusions[Key(config: config?.path, entry: entry)] ?? .relative
    }

    /// The same for one from its `included`.
    func inclusion(_ entry: String, in config: URL?) -> Inclusion {
        inclusions[Key(config: config?.path, entry: entry)] ?? .relative
    }

    /// `path` without the `/private` it starts with, in any case; nil when it doesn't.
    private static func withoutPrivate(_ path: String) -> String? {
        let prefix = "/private"
        guard (path.lowercased() + "/").hasPrefix(prefix + "/") else { return nil }
        return path.count == prefix.count ? "/" : String(path.dropFirst(prefix.count))
    }
}
