//
//  MirrorScopeBuilder.swift
//  SwiftLintRuleStudio
//
//  Reads what a simulation mirror must reach from the root config and those it pulls in.
//

import Foundation

/// Accumulates a ``MirrorScope`` while walking the root config and the configs it pulls in,
/// then places what they reach once it knows how far up they climb.
nonisolated struct MirrorScopeBuilder {
    /// A path a config names, standardized and absolute, and how it was written.
    struct Target {
        let written: String
        let config: String
        let components: [String]
        /// The highest folder it climbs to on its way, which may be above where it ends, as in
        /// `../../App/Sources`.
        let highest: [String]

        init(written: String, config: String, base: [String], parts: [String]) {
            self.written = written
            self.config = config
            components = MirrorPaths.standardized(base + parts)
            let ways = parts.indices.map { MirrorPaths.standardized(base + parts[...$0]) }
            highest = ([base] + ways).min { $0.count < $1.count } ?? base
        }

        var path: String { "/" + components.dropFirst().joined(separator: "/") }
    }

    /// One config's own `included` and `excluded`, and its place in the chain SwiftLint merges:
    /// below the configs it pulls in as `parent_config`, above one it pulls in as `child_config`.
    struct Layer {
        let order: Int
        var included: [Target] = []
        var excluded: [String] = []
        /// The two as written, for ``SwiftLintFileWalk``.
        let written: SwiftLintFileWalk.Config
    }

    /// The `included` entries, placed.
    struct Included {
        /// Each as ``MirrorLinkReach`` holds one.
        var entries: [[String]] = []
        /// Those that lead beside the workspace through links again, from the real place the first
        /// such link to anything but a folder holding the workspace has, or the end of the way.
        var rewritten: [[String]] = []
        /// What beside the workspace the mirror must hold for them.
        var hosted = MirrorHosted()
    }

    struct Placed {
        let anchor: String
        let lintRoot: String
        let included: Included
        let referencedConfigs: [WorkspaceMirrorPlan.File]
    }

    let root: URL
    let rootComponents: [String]
    var configGraph: Set<String> = []
    /// Absolute, as SwiftLint makes them: each config's folder joined with the entry. Once
    /// ``merge(as:)`` has run, what the merged configuration excludes.
    private(set) var excludedPatterns: [String] = []
    /// The merged configuration excludes something.
    var excludesAnything: Bool { !excludedPatterns.isEmpty }
    private(set) var includedTargets: [Target] = []
    private var referencedTargets: [(target: Target, file: URL)] = []
    private var layers: [Layer] = []
    /// The configs in the order SwiftLint merges them, as written.
    var writtenConfigs: [SwiftLintFileWalk.Config] { orderedLayers.map(\.written) }
    private var orderedLayers: [Layer] { layers.sorted { $0.order < $1.order } }
    /// Whether SwiftLint surely reads the same `included` and `excluded` from the same configs.
    private(set) var readsAllConfigs = true
    /// The links beside the workspace the mirror recreates though nothing is excluded, once
    /// ``merge(as:)`` has run: every entry through one goes by it, as nothing else can be in its place.
    private(set) var recreatedLinks: Set<String> = []
    private var visited: Set<String> = []

    init(root: URL) {
        self.root = root
        rootComponents = root.pathComponents
    }

    /// The `excluded` entry `written` in a config read relative to `base`, absolute.
    private func exclusion(_ written: String, base: URL) -> String {
        let (entry, entryBase) = WorkingDirectoryVariable.expand(written, in: base, workspaceRoot: root)
        return MirrorPaths.unprivate(MirrorPaths.absolute(entry, base: entryBase.path) ?? entry)
    }

    /// Merges the configs as SwiftLint does in `walk`, made with ``writtenConfigs``: a parent's
    /// exclusion of a folder a child includes keeps nothing out, where SwiftLint spells the two the
    /// same (see ``SwiftLintFileWalk/mergedEntries()``).
    mutating func merge(as walk: SwiftLintFileWalk) {
        let merged = walk.mergedEntries()
        let ordered = orderedLayers
        includedTargets = merged.included.map { ordered[$0.config].included[$0.index] }
        excludedPatterns = merged.excluded.map { ordered[$0.config].excluded[$0.index] }
        guard !excludesAnything else { return }
        var found = 0
        repeat {
            found = recreatedLinks.count
            for case .through(let route) in includedTargets.map({ way(to: $0) }) {
                recreatedLinks.formUnion(route.links)
            }
        } while recreatedLinks.count > found
    }

    mutating func visit(_ config: URL, base: URL, order: Int = 0) throws {
        guard visited.insert(config.standardizedFileURL.path).inserted else { return }
        guard let keys = RawConfigKeys.read(config) else {
            readsAllConfigs = false
            return
        }
        readsAllConfigs = readsAllConfigs && keys.isExact
        var layer = Layer(
            order: order,
            excluded: keys.excluded.map { exclusion($0, base: base) },
            written: .init(file: layers.isEmpty ? nil : config, included: keys.included, excluded: keys.excluded)
        )
        for written in keys.included {
            let (entry, entryBase) = WorkingDirectoryVariable.expand(written, in: base, workspaceRoot: root)
            let trimmed = entry.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("/"), !trimmed.hasPrefix("~") else {
                throw MirrorUnsupportedSetupError(
                    reason: "The configuration's `included` names \(written), an absolute path, which in a copy of "
                        + "the workspace still names the original files. Make it relative to the workspace to simulate."
                )
            }
            let parts = trimmed.split(separator: "/").map(String.init)
            layer.included.append(
                Target(written: written, config: config.lastPathComponent, base: entryBase.pathComponents, parts: parts)
            )
        }
        layers.append(layer)
        if let parent = keys.parentConfig {
            try follow(parent, from: config, order: order - 1)
        }
        if let child = keys.childConfig {
            try follow(child, from: config, order: order + 1)
        }
    }

    /// Records a `parent_config`/`child_config` the mirror must hold, and walks it; `order` is its
    /// place in the chain SwiftLint merges (see ``Layer``).
    private mutating func follow(_ reference: String, from config: URL, order: Int) throws {
        if reference.hasPrefix("http://") || reference.hasPrefix("https://") {
            // SwiftLint fetches it in the mirror as it does in the workspace, but the mirror
            // can't rewrite it, and it can turn the rule off.
            throw MirrorUnsupportedSetupError(
                reason: "\(config.lastPathComponent) pulls in \(reference), a remote configuration, which can turn "
                    + "rules off where the copy of the workspace can't turn them back on."
            )
        }
        guard !reference.hasPrefix("/"), !reference.hasPrefix("~") else {
            throw MirrorUnsupportedSetupError(
                reason: "\(config.lastPathComponent) pulls in \(reference) by an absolute path, which in a copy of "
                    + "the workspace still names the original, unchanged."
            )
        }
        // SwiftLint fills in an environment variable; this looks for a file named with it.
        if reference.contains("${") { readsAllConfigs = false }
        let target = Target(
            written: reference,
            config: config.lastPathComponent,
            base: config.deletingLastPathComponent().pathComponents,
            parts: reference.split(separator: "/").map(String.init)
        )
        // Where a link is SwiftLint reads it by the link's path, and what it holds relative to the link's
        // folder. `standardizedFileURL` would follow it when `reference` holds a `..`.
        let file = URL(fileURLWithPath: target.path)
        guard FileManager.default.fileExists(atPath: file.path) else {
            // SwiftLint goes on as if it were empty, and only the first config's paths it spells its own way.
            layers.append(Layer(order: order, written: .init(file: file, included: [], excluded: [])))
            return
        }
        referencedTargets.append((target, file))
        configGraph.insert(file.path)
        try visit(file, base: file.deletingLastPathComponent(), order: order)
    }

    // MARK: - Placing

    /// Picks the anchor — as far up as the furthest path climbs, and above `holder`, when there is
    /// one — and places every path there.
    func place(below holder: String? = nil) throws -> Placed {
        var climb = 1
        let climbs = includedTargets.map { ($0, climbThroughLinks(to: $0)) } + referencedTargets.map { ($0.target, 0) }
        for (target, throughLinks) in climbs {
            let top = min(commonPrefixCount(target.components), commonPrefixCount(target.highest))
            let levels = max(rootComponents.count - top, throughLinks)
            guard levels <= MirrorScope.maximumClimb else {
                throw MirrorUnsupportedSetupError(
                    reason: "\(target.config) names \(target.written), more than \(MirrorScope.maximumClimb) "
                        + "folders above the workspace."
                )
            }
            climb = max(climb, levels)
        }
        if let holder {
            climb = max(climb, rootComponents.count - URL(fileURLWithPath: holder).pathComponents.count + 1)
        }
        if isHolderShort(ofConfigAbove: climb) { climb += 1 }
        climb = min(climb, rootComponents.count - 1)
        let anchorCount = rootComponents.count - climb
        let anchor = "/" + rootComponents.prefix(anchorCount).dropFirst().joined(separator: "/")
        let lintRoot = rootComponents.dropFirst(anchorCount).joined(separator: "/")
        try checkReserved(lintRoot, written: lintRoot, config: "the workspace")
        // SwiftLint makes each entry a pattern starting with its config's path, where `[` starts a
        // set of characters; the container, elsewhere, takes the anchor's path away.
        if anchor.contains("["), excludesAnything || !includedTargets.isEmpty {
            throw MirrorUnsupportedSetupError(
                reason: "The workspace is in \(anchor), whose path holds a `[`. SwiftLint reads the "
                    + "configuration's `included` and `excluded` entries as patterns starting with that path, where "
                    + "`[` starts a set of characters, so they don't name the folders they're written for."
            )
        }
        // The mirror writes each `excluded` entry to name its place in the container (see
        // ``MirrorPaths/mirroredExclusion(_:base:mirrorBase:anchor:outsideFolders:)``); one
        // starting above the folder the container stands for has none.
        if let above = excludedPatterns.first(where: { MirrorPaths.startsAbove($0, anchor) }) {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration's `excluded` has \(above), which starts above \(anchor), the folder a copy "
                    + "of the workspace stands for."
            )
        }
        let included = try placeIncluded(anchorCount: anchorCount)

        let referenced = try referencedTargets.map { target, file in
            let common = commonPrefixCount(target.components)
            let path = (Array(rootComponents[anchorCount..<common]) + target.components.dropFirst(common))
                .joined(separator: "/")
            try checkReserved(path, written: target.written, config: target.config)
            return WorkspaceMirrorPlan.File(source: file, path: path)
        }
        return Placed(
            anchor: anchor,
            lintRoot: lintRoot,
            included: included,
            referencedConfigs: referenced
        )
    }

    /// The `included` entries as ``MirrorLinkReach`` holds them, and what beside the workspace
    /// the mirror must hold for them.
    private func placeIncluded(anchorCount: Int) throws -> Included {
        var included = Included()
        for target in includedTargets {
            let common = commonPrefixCount(target.components)
            let below = Array(target.components.dropFirst(common))
            included.entries.append(relativeToRoot(target.components))
            let literal = Array(below.prefix { !MirrorLinkReach.hasGlob($0) })
            let isBeside = common < rootComponents.count
            if isBeside {
                guard !literal.isEmpty else {
                    throw MirrorUnsupportedSetupError(
                        reason: "The configuration's `included` names \(target.written), a folder holding the "
                            + "workspace, or a pattern over one."
                    )
                }
                try checkReserved(
                    (rootComponents.prefix(common) + literal).dropFirst(anchorCount).joined(separator: "/"),
                    written: target.written,
                    config: target.config
                )
            }
            switch way(to: target) {
            case .nothing:
                continue

            case .asSpelled:
                if isBeside {
                    included.hosted.add(MirrorPaths.asOnDisk(literal, under: Array(rootComponents.prefix(common))))
                }

            case .through(let route):
                guard !route.endsAboveWorkspace else {
                    throw MirrorUnsupportedSetupError(
                        reason: "\(target.config) names \(target.written) in `included`, which leads through a "
                            + "symlink to \(route.end), a folder that holds the workspace."
                    )
                }
                let place = URL(fileURLWithPath: route.link ?? route.end).pathComponents
                included.rewritten.append(relativeToRoot(place) + below.dropFirst(route.steps))
                let isSpelled = !excludesAnything || literal.count < below.count || isFile(target)
                included.hosted.add(route, workspace: root.path, isSpelled: isSpelled)
            }
        }
        return included
    }

    /// `components`, an absolute path's, as ``MirrorLinkReach`` holds an entry.
    private func relativeToRoot(_ components: [String]) -> [String] {
        let common = commonPrefixCount(components)
        return Array(repeating: "..", count: rootComponents.count - common) + components.dropFirst(common)
    }

    private func isFile(_ target: Target) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: target.path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    /// Refuses a path whose first folder in the container is one the container keeps for itself.
    private func checkReserved(_ path: String, written: String, config: String) throws {
        let first = path.split(separator: "/").first.map(String.init) ?? ""
        guard ![MirrorScope.outsideFolderName, MirrorScope.lockFileName].contains(first) else {
            throw MirrorUnsupportedSetupError(
                reason: "\(config) names \(written), under a folder named \(first), which the simulation keeps "
                    + "for itself."
            )
        }
    }

    /// How many leading components `components` shares with the workspace's, ignoring case as
    /// the volumes macOS defaults to do.
    func commonPrefixCount(_ components: [String]) -> Int {
        zip(components, rootComponents).prefix { $0.caseInsensitiveCompare($1) == .orderedSame }.count
    }
}
