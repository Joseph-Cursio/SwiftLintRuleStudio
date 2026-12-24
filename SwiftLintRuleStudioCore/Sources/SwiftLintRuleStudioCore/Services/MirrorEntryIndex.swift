//
//  MirrorEntryIndex.swift
//  SwiftLintRuleStudio
//
//  Looks folders up among many `included` entries.
//

import Foundation

/// `included` entries, each its standardized path components relative to the workspace, `..` first for one beside it.
///
/// A pattern through `/System/Volumes/Data` is read as all it matches (see ``MirrorDataVolumeEntries``), which can be
/// thousands of paths. So those without a glob are looked up by name, not compared with each folder one by one.
/// Names are compared as ``MirrorLinkReach`` compares them.
nonisolated struct MirrorEntryIndex: Sendable, Equatable, ExpressibleByArrayLiteral {
    private let entries: [[String]]
    /// Those that hold a glob.
    private let patterns: [[String]]
    /// The others, and every path above one of them.
    private let plain: Set<[String]>
    private let abovePlain: Set<[String]>

    init(_ entries: [[String]]) {
        self.entries = entries
        patterns = entries.filter { $0.contains(where: MirrorLinkReach.isPattern) }
        plain = Set(entries.filter { !$0.contains(where: MirrorLinkReach.isPattern) }.map(Self.key))
        abovePlain = plain.reduce(into: []) { above, entry in
            for count in entry.indices where count > 0 { above.insert(Array(entry[..<count])) }
        }
    }

    init(arrayLiteral elements: [String]...) {
        self.init(elements)
    }

    static func == (first: Self, second: Self) -> Bool { first.entries == second.entries }

    /// Whether `path` is an entry, or lies on the way to one.
    func hasEntry(atOrBelow path: String) -> Bool {
        let folder = Self.key(Self.components(of: path))
        return plain.contains(folder) || abovePlain.contains(folder)
            || patterns.contains { MirrorLinkReach.isOnTheWay(path, to: $0) }
    }

    /// Whether an entry lies past `path`.
    func hasEntry(below path: String) -> Bool {
        let components = Self.components(of: path)
        return abovePlain.contains(Self.key(components))
            || patterns.contains { $0.count > components.count && MirrorLinkReach.isOnTheWay(path, to: $0) }
    }

    /// Whether `path` is an entry or lies beneath one.
    func holds(_ path: String) -> Bool {
        deepestPlain(holding: path) != nil || MirrorLinkReach.isWithin(path, anyOf: patterns)
    }

    /// See ``MirrorLinkReach/walkStartDepth(of:in:)``.
    func walkStartDepth(of path: String) -> Int? {
        let within = patterns.filter { MirrorLinkReach.isWithin(path, anyOf: [$0]) }
        let depth = MirrorLinkReach.walkStartDepth(of: path, in: within)
        guard within.isEmpty || depth != nil else { return nil }
        return [depth, deepestPlain(holding: path)].compactMap(\.self).max()
    }

    /// How many components the longest entry without a glob has that `path` is or lies beneath.
    private func deepestPlain(holding path: String) -> Int? {
        let folder = Self.key(Self.components(of: path))
        return (0...folder.count).last { plain.contains(Array(folder[..<$0])) }
    }

    private static func components(of path: String) -> [String] {
        path.split(separator: "/").map(String.init)
    }

    private static func key(_ components: [String]) -> [String] {
        components.map { $0.folding(options: .caseInsensitive, locale: nil) }
    }
}
