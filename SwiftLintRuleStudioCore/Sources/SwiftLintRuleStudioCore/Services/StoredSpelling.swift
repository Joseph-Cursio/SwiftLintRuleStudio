//
//  StoredSpelling.swift
//  SwiftLintRuleStudio
//
//  Folder names spelled as the disk stores them, which a URL may not keep.
//

import Foundation

/// How the disk spells a path. An accented letter can be stored as one character, as a folder made in
/// Terminal mostly has it, or as a letter and a mark. The disk takes the two for the same name, and so does
/// Swift for equal strings, but a `URL` always spells the second.
///
/// SwiftLint 0.65.1 compares such paths as they are spelled. It starts from the workspace's path as a `URL`
/// spells it, and with `excluded` set gets its files as the disk does. Where the two differ:
/// - no `excluded` entry matches anything there;
/// - looking for a file's nested config, it doesn't know the workspace's folder when it gets there, and goes
///   on to the folders above it.
///
/// It also cuts the end off a path for each accent and emoji in it, however stored, so an entry naming a file
/// may miss it.
///
/// So a copy of the workspace must have the folders with such names on the way to it, spelled as they are.
/// `FileManager` spells what it makes as a `URL` does; ``makeFolder(at:in:)`` keeps the spelling it is given.
nonisolated enum StoredSpelling {
    /// `url`'s real path, as stored; nil when nothing is there.
    static func realPath(of url: URL) -> String? {
        guard let real = realpath(url.path, nil) else { return nil }
        defer { free(real) }
        return String(cString: real)
    }

    /// Whether a `URL` spells `path`, as stored, in another way.
    static func differsFromURL(_ path: String) -> Bool {
        !path.utf8.elementsEqual(URL(fileURLWithPath: path).path.utf8)
    }

    /// `ending`, the last names of the real path `path`, as stored. A link's stay as they are.
    static func ending(of path: String, asLongAs ending: String) -> String {
        guard let real = realPath(of: URL(fileURLWithPath: path)) else { return ending }
        let names = real.split(separator: "/").suffix(ending.split(separator: "/").count)
        let stored = names.joined(separator: "/")
        // Equal, as strings are, when only the spelling differs.
        return stored == ending ? stored : ending
    }

    /// The accented letters, emoji and the like in the real path `path`, as stored; no more than fit a name.
    static func marks(in path: String) -> String {
        let real = realPath(of: URL(fileURLWithPath: path)) ?? path
        return String(real.filter { !$0.isASCII }.prefix(20))
    }

    /// How many folders above the one at `path`, as stored, the nearest is that has no accent or the like in its
    /// name, nor in any above it; at least 1.
    static func climb(aboveNamesOf path: String) -> Int {
        let names = path.split(separator: "/")
        let first = names.firstIndex { !$0.allSatisfy(\.isASCII) }
        return max(1, names.count - (first ?? names.count))
    }

    /// Makes the folder at `path` in the one at `base`, and those on the way to it that aren't there.
    static func makeFolder(at path: String, in base: String) throws {
        var folder = base
        for name in path.split(separator: "/") {
            folder += "/" + name
            guard mkdir(folder, 0o777) == 0 || errno == EEXIST else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }
}
