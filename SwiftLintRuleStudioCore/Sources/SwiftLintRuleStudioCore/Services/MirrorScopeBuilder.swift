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
    /// ``merge(as:)`` has run, what the merged configuration excludes, but for a pattern that matches nothing.
    private(set) var excludedPatterns: [String] = []
    /// The merged configuration excludes something, once ``merge(as:)`` has run; it may match nothing.
    private(set) var excludesAnything = false
    /// How SwiftLint reads the entries of a workspace in `/tmp`, `/var` or `/etc`, once ``merge(as:)`` has run; nil
    /// for any other, where a path has one spelling.
    private(set) var privateEntries: MirrorPrivateEntries?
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
    /// How the configs name each other. Set it, with the root config alone, before visiting that.
    var references: ConfigReferenceGraph?

    /// The workspace's path as the app hands it to SwiftLint, which `${PWD}` stands for.
    let workingDirectory: URL

    /// `root` is the workspace's real path, and `workingDirectory` its path as opened.
    init(root: URL, workingDirectory: URL) {
        self.root = root
        self.workingDirectory = workingDirectory
        rootComponents = root.pathComponents
    }

    /// `written`, a path in a config, with its environment variables filled in as the mirror's configs
    /// have them.
    private func filled(_ written: String) -> String {
        ConfigPathVariables.fill(written, workspaceRoot: root)
    }

    /// Merges the configs as SwiftLint does in `walk`, made with ``writtenConfigs``: a parent's
    /// exclusion of a folder a child includes keeps nothing out, where SwiftLint spells the two the
    /// same (see ``SwiftLintFileWalk/mergedEntries()``).
    mutating func merge(as walk: SwiftLintFileWalk) {
        let merged = walk.mergedEntries()
        let ordered = orderedLayers
        includedTargets = merged.included.map { ordered[$0.config].included[$0.index] }
        excludesAnything = !merged.excluded.isEmpty
        // `root` keeps the prefix where the folder has no path without it.
        if MirrorScope.isUnderPrivate(workingDirectory), !MirrorRegions.isInside(root.path, "/private") {
            privateEntries = MirrorPrivateEntries(merged: merged, of: walk.configs)
        }
        excludedPatterns = merged.excluded.compactMap { entry in
            let pattern = ordered[entry.config].excluded[entry.index]
            guard privateEntries != nil else { return pattern }
            switch MirrorPrivateEntries.exclusion(entry) {
            case .cancelled, .matchesNothing: return nil
            case .hidden(let hidden): return hidden
            case .relative: return pattern
            }
        }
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
        let read = RawConfigKeys.read(config)
        references?.check(read, at: config.path)
        guard let keys = read else {
            readsAllConfigs = false
            return
        }
        readsAllConfigs = readsAllConfigs && keys.isExact
        var layer = Layer(
            order: order,
            excluded: keys.excluded.map { MirrorPaths.exclusionPattern($0, base: base, workspaceRoot: root) },
            written: .init(
                file: layers.isEmpty ? nil : config,
                included: keys.included.map(filled),
                excluded: keys.excluded.map(filled)
            )
        )
        for written in keys.included {
            let entry = filled(written)
            try checkPattern(entry, written: written)
            let trimmed = MirrorPaths.fromFolder(entry, base: base.path, workspaceRoot: root)
                .trimmingCharacters(in: .whitespaces)
            let parts = MirrorPaths.components(of: trimmed)
            layer.included.append(
                Target(written: written, config: config.lastPathComponent, base: base.pathComponents, parts: parts)
            )
        }
        layers.append(layer)
        if let parent = keys.parentConfig {
            try follow(parent, from: config, order: order, step: -1)
        }
        if let child = keys.childConfig {
            try follow(child, from: config, order: order, step: 1)
        }
    }

    /// Records a `parent_config` (a `step` of -1) or `child_config` (1) the mirror must hold, and walks it.
    /// `order` is `config`'s place in the chain SwiftLint merges (see ``Layer``).
    private mutating func follow(_ written: String, from config: URL, order: Int, step: Int) throws {
        let reference = filled(written)
        if reference.hasPrefix("http://") || reference.hasPrefix("https://") {
            // SwiftLint fetches it in the mirror as it does in the workspace, but the mirror
            // can't rewrite it, and it can turn the rule off.
            throw MirrorUnsupportedSetupError(
                reason: "\(config.lastPathComponent) pulls in \(written), a remote configuration, which can turn "
                    + "rules off where the copy of the workspace can't turn them back on."
            )
        }
        if ConfigPathVariables.remain(in: reference) { readsAllConfigs = false }
        let folder = config.deletingLastPathComponent()
        let path = MirrorPaths.fromFolder(reference, base: folder.path, workspaceRoot: root)
        let target = Target(
            written: written,
            config: config.lastPathComponent,
            base: folder.pathComponents,
            parts: MirrorPaths.components(of: path)
        )
        // Where a link is SwiftLint reads it by the link's path, and what it holds relative to the link's
        // folder. `standardizedFileURL` would follow it when `path` holds a `..`, as SwiftLint does only for
        // one written absolute, which `path` has followed already.
        let file = URL(fileURLWithPath: target.path)
        references?.add(
            parent: step < 0 ? file.path : config.path,
            child: step < 0 ? config.path : file.path,
            namedBy: config.path
        )
        guard FileManager.default.fileExists(atPath: file.path) else {
            // SwiftLint goes on as if it were empty, and only the first config's paths it spells its own way.
            layers.append(Layer(order: order + step, written: .init(file: file, included: [], excluded: [])))
            return
        }
        referencedTargets.append((target, file))
        configGraph.insert(file.path)
        try visit(file, base: file.deletingLastPathComponent(), order: order + step)
    }

    // MARK: - Placing

    /// Picks the anchor — as far up as the furthest path climbs or an exclusion starts, at least `least` folders
    /// above the workspace, and above `holder`, when there is one — and places every path there.
    ///
    /// With `pastReferenced` it isn't a folder whose config the configuration pulls in: SwiftLint looking up
    /// from the workspace's files passes over that one, and the container's top is where it must stop. Nor is it
    /// one an exclusion takes, or matches anything in: that would match the outside folder too.
    func place(below holder: String? = nil, climbing least: Int = 1, pastReferenced: Bool = false) throws -> Placed {
        var climb = least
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
        while pastReferenced, climb < rootComponents.count - 1, isReferencedConfig(above: climb) { climb += 1 }
        // Not up to `/`: the container would stand for `/private` too, and a wildcard there would match otherwise.
        let furthest = max(climb, min(MirrorScope.maximumClimb, rootComponents.count - 2))
        func isShortOfExclusion() -> Bool {
            let folder = folder(above: climb)
            // With a glob in its own path, every pattern seems to start above it.
            return !MirrorLinkReach.hasGlob(folder) && excludedPatterns.contains { MirrorPaths.startsAbove($0, folder) }
        }
        while climb < furthest, isShortOfExclusion() { climb += 1 }
        climb = min(climb, rootComponents.count - 1)
        try checkPatterns(from: folder(above: climb))
        if climb < rootComponents.count - 1, isExcludedInto(folder(above: climb)) { climb += 1 }
        let anchorCount = rootComponents.count - climb
        let anchor = folder(above: climb)
        let lintRoot = rootComponents.dropFirst(anchorCount).joined(separator: "/")
        try checkReserved(lintRoot, written: lintRoot, config: "the workspace")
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
            let literal = MirrorLinkReach.literal(of: below, in: target.components)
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

    /// How many leading components `components` shares with the workspace's. One in another case counts only
    /// where the disk ignores case: where it doesn't, `TOP/ws` is beside `top/ws`, and may not be there.
    func commonPrefixCount(_ components: [String]) -> Int {
        let pairs = Array(zip(components, rootComponents))
        return pairs.indices.prefix { index in
            let (component, own) = pairs[index]
            guard component != own else { return true }
            return component.caseInsensitiveCompare(own) == .orderedSame
                && MirrorPaths.isSameItem(components[...index], rootComponents[...index])
        }.count
    }
}
