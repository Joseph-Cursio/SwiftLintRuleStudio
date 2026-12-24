//
//  LinkedSettings.swift
//  SwiftLintRuleStudio
//
//  What a file and the configs it pulls in set, besides which rules run
//

import Foundation
import Yams

/// An `excluded` or `included` entry.
nonisolated struct ConfiguredPath: Sendable {
    /// As the workspace's own config would have it, or absolute if it is written so.
    let value: String
    /// Absolute and standardized, with a trailing `/` if the entry is written as a folder:
    /// SwiftLint compares entries as URLs, which tell `Pods/` from `Pods`, and `.`, or an
    /// empty one, from `../Foo`. It spells those of the first config it reads anew: the
    /// workspace's folder, and each above it, has the `/`, and no other does.
    let path: String

    /// `isFirst` says whether the config is the first of those SwiftLint merges.
    init(written: String, folder: URL, workspaceRoot: URL, isFirst: Bool) {
        let filled = ConfigPathVariables.fill(written, workspaceRoot: workspaceRoot)
        let (relative, base) = WorkingDirectoryVariable.expand(filled, in: folder, workspaceRoot: workspaceRoot)
        let isAbsolute = relative.hasPrefix("/") || relative.hasPrefix("~/")
        // The folder is standardized before the entry joins it: that drops a
        // `/private` the file walk spells and the workspace's path may not, which
        // standardizing does only for a path that exists.
        let url = isAbsolute
            ? LinkedConfigPath.file(relative, in: base, workspaceRoot: workspaceRoot)
            : base.standardizedFileURL.appendingPathComponent(relative)
        let plain = url.standardizedFileURL.path
        let holdsWorkspace = (workspaceRoot.standardizedFileURL.path + "/").hasPrefix(plain + "/")
        path = plain + ((isFirst ? holdsWorkspace : MirrorPaths.namesFolder(filled)) ? "/" : "")
        value = isAbsolute ? relative : ConfigTreeDiscovery.path(of: url, from: workspaceRoot)
    }

    /// The entries of `entries` that `others` doesn't have, each once. `Pods/` and `./Pods` are `Pods` here: SwiftLint
    /// lints the same files whichever is written.
    static func entries(_ entries: [String], notIn others: [String] = []) -> [String] {
        var seen = Set(others.map(plain))
        return entries.filter { seen.insert(plain($0)).inserted }
    }

    private static func plain(_ entry: String) -> String {
        var plain = Substring(entry)
        while plain.hasPrefix("./") { plain = plain.dropFirst(2) }
        while plain.count > 1, plain.hasSuffix("/") { plain = plain.dropLast() }
        return plain.isEmpty ? "." : String(plain)
    }
}

/// What SwiftLint goes by for a file and the configs it pulls in, besides the rule lists.
struct MergedSettings {
    /// Each rule's, under its current name.
    var rules: [String: RuleConfiguration]
    var included: [String]
    var excluded: [String]
    var reporter: String?
    /// The settings the app doesn't model.
    var options: [String: Node]
    /// Those of them that say something of the rules after all, which counts there: `enabled_rules` is read as
    /// `opt_in_rules`, and a rule's `[warning, error]` list or bare severity as its settings.
    var optionsAboutRules: Set<String>
    /// What `custom_rules` holds, by key, those of all the configs together.
    var customRules: [String: Node]
}

/// The settings of the configs a file pulls in with `parent_config` and `child_config`, and of those they pull in.
/// SwiftLint merges each onto the ones before it (`Configuration.merged(withChild:)`), the furthest parent first.
struct LinkedSettings: Equatable, Sendable {
    private struct Layer: Equatable {
        /// Its path from the workspace, or its URL.
        let name: String
        let rules: [String: RuleConfiguration]
        /// The rules it names without a value, or with one SwiftLint can't read, that SwiftLint then takes as set, to
        /// nothing. See ``LinkedSettings/emptyRules(in:)``.
        let emptyRules: Set<String>
        let included: [ConfiguredPath]
        let excluded: [ConfiguredPath]
        let reporter: String?
        let options: [String: Node]
        let customRules: [String: Node]

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.rules == rhs.rules && lhs.reporter == rhs.reporter && lhs.options == rhs.options
                && lhs.included.map(\.value) == rhs.included.map(\.value)
                && lhs.excluded.map(\.value) == rhs.excluded.map(\.value)
        }
    }

    private var parents: [Layer] = []
    private var children: [Layer] = []
    /// The folder of the file itself.
    private var workspaceRoot = URL(fileURLWithPath: "/")

    init() {
        // Of a file that pulls in nothing.
    }

    /// `configs` are the ones pulled in, in the order SwiftLint merges them. Like ``LinkedRuleLists``, they say
    /// nothing if SwiftLint can't use one of them.
    init(_ configs: [DiscoveredConfig], workspaceRoot: URL) {
        guard !configs.contains(where: { $0.failsInSwiftLint || $0.config?.hasOnlyRulesConflict == true }) else {
            return
        }
        self.workspaceRoot = workspaceRoot
        for linked in configs {
            guard let config = linked.config, let position = linked.rootGraphPosition else { continue }
            let layer = Self.layer(
                config,
                name: linked.relativePath,
                folder: linked.directoryPath,
                workspaceRoot: workspaceRoot,
                isFirst: position < 0 && parents.isEmpty
            )
            if position < 0 {
                parents.append(layer)
            } else {
                children.append(layer)
            }
        }
    }

    /// Two projects whose configs pull in the same are alike, wherever they are.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.parents == rhs.parents && lhs.children == rhs.children
    }

    /// What SwiftLint goes by for `own`, the file.
    func around(_ own: YAMLConfig) -> MergedSettings {
        let aboutRules = Set(own.shorthandRules.keys).union(["enabled_rules"])
        guard !parents.isEmpty || !children.isEmpty else {
            return MergedSettings(
                rules: own.ruleSettings,
                included: own.included ?? [],
                excluded: own.excluded ?? [],
                reporter: own.reporter,
                options: own.passthroughNodes,
                optionsAboutRules: aboutRules,
                customRules: own.customRulesNodes
            )
        }
        let ownLayer = layer(ofFile: own)
        let layers = parents + [ownLayer] + children
        let paths = Self.paths(of: layers)
        // The file's own entries stay as they are written.
        let written = Dictionary(
            zip(ownLayer.included + ownLayer.excluded, (own.included ?? []) + (own.excluded ?? []))
                .map { ($0.path, $1) }
        ) { first, _ in first }
        return MergedSettings(
            // Settings SwiftLint rejects are shown when no config has others, as for a file that pulls in nothing.
            rules: Self.rules(of: layers).merging(own.ruleSettings.filter { ruleId, _ in
                !children.contains { $0.emptyRules.contains(ruleId) }
            }) { taken, _ in taken },
            included: ConfiguredPath.entries(paths.included.map { written[$0.path] ?? $0.value }),
            excluded: ConfiguredPath.entries(paths.excluded.map { written[$0.path] ?? $0.value }),
            reporter: layers[0].reporter,
            options: Self.options(of: layers, own: ownLayer),
            optionsAboutRules: aboutRules,
            customRules: layers.reduce(into: [:]) { $0.merge($1.customRules) { _, later in later } }
        )
    }

    /// The settings SwiftLint takes for `ruleId`, with where they come from, if a config the file pulls in has them
    /// and not `own`, the file.
    func settings(of ruleId: String, around own: YAMLConfig) -> (RuleConfiguration, LinkedSettingsSource)? {
        guard !parents.isEmpty || !children.isEmpty else { return nil }
        let layers = parents.map { ($0, LinkedSettingsSource.parentConfig($0.name) as LinkedSettingsSource?) }
            + [(layer(ofFile: own), nil)]
            + children.map { ($0, .childConfig($0.name)) }
        guard let last = Self.lastSettings(of: ruleId, in: layers) else {
            // Nobody sets anything, but such a child would hide what the file gets.
            let name = RuleSwitches.canonical(ruleId)
            return children.last { $0.emptyRules.contains(name) }
                .map { (RuleConfiguration(), .childConfig($0.name)) }
        }
        return last.1.map { (last.0, $0) }
    }

    /// The settings `ruleId` has without the file's own, unless a config read after it has some.
    func settingsBeforeFile(of ruleId: String) -> RuleConfiguration? {
        Self.lastSettings(of: ruleId, in: parents.map { ($0, ()) })?.0
    }

    /// The settings of the last of `layers` that has any for `ruleId`, and what stands beside that one.
    private static func lastSettings<Source>(
        of ruleId: String,
        in layers: [(Layer, Source)]
    ) -> (RuleConfiguration, Source)? {
        let name = RuleSwitches.canonical(ruleId)
        return layers.reduce(nil) { last, next in
            if let settings = next.0.rules[name] { return (settings, next.1) }
            return last != nil && next.0.emptyRules.contains(name) ? (RuleConfiguration(), next.1) : last
        }
    }

    private func layer(ofFile own: YAMLConfig) -> Layer {
        Self.layer(
            own,
            name: ConfigTreeDiscovery.configFileName,
            folder: workspaceRoot,
            workspaceRoot: workspaceRoot,
            isFirst: parents.isEmpty
        )
    }

    private static func layer(
        _ config: YAMLConfig,
        name: String,
        folder: URL,
        workspaceRoot: URL,
        isFirst: Bool
    ) -> Layer {
        func paths(_ written: [String]?) -> [ConfiguredPath] {
            (written ?? []).map {
                ConfiguredPath(written: $0, folder: folder, workspaceRoot: workspaceRoot, isFirst: isFirst)
            }
        }
        return Layer(
            name: name,
            // `force_cast: true` or `force_cast: 130` sets nothing, and leaves what an earlier config sets.
            rules: config.ruleSettings.filter { ruleId, settings in takes(settings, for: ruleId, in: config) },
            emptyRules: emptyRules(in: config.passthroughNodes),
            included: paths(config.included),
            excluded: paths(config.excluded),
            reporter: config.reporter,
            options: config.passthroughNodes,
            customRules: config.customRulesNodes
        )
    }

    /// What a later config has for a rule takes the place of all that an earlier one sets, even if it is nothing.
    private static func rules(of layers: [Layer]) -> [String: RuleConfiguration] {
        layers.reduce(into: [:]) { rules, layer in
            for ruleId in layer.emptyRules where rules[ruleId] != nil { rules[ruleId] = RuleConfiguration() }
            rules.merge(layer.rules) { _, later in later }
        }
    }

    /// A config's `excluded` entries drop the `included` entries before it that name the same path, and the other
    /// way round. Each path is kept once.
    private static func paths(of layers: [Layer]) -> (included: [ConfiguredPath], excluded: [ConfiguredPath]) {
        var included: [ConfiguredPath] = []
        var excluded: [ConfiguredPath] = []
        for layer in layers {
            let (includedHere, excludedHere) = (layer.included.map(\.path), layer.excluded.map(\.path))
            included = included.filter { !excludedHere.contains($0.path) && !includedHere.contains($0.path) }
                + layer.included
            excluded = excluded.filter { !includedHere.contains($0.path) && !excludedHere.contains($0.path) }
                + layer.excluded
        }
        return (included, excluded)
    }

    /// SwiftLint takes most options from the last config alone, whether it sets them or not, the cache's folder from
    /// the first, and the lowest `warning_threshold` of all. It checks its own version against each one's
    /// `swiftlint_version`.
    private static func options(of layers: [Layer], own: Layer) -> [String: Node] {
        var options = own.options
        for key in [
            "allow_zero_lintable_files", "baseline", "check_for_updates", "indentation", "lenient", "strict",
            "write_baseline",
        ] {
            options[key] = layers.last?.options[key]
        }
        options["cache_path"] = layers.first?.options["cache_path"]
        let thresholds = layers.compactMap { $0.options["warning_threshold"] }
        if let lowest = thresholds.filter({ $0.int != nil }).min(by: { ($0.int ?? 0) < ($1.int ?? 0) }) {
            options["warning_threshold"] = lowest
        }
        let versions = layers.compactMap { $0.options["swiftlint_version"] }
        let numbers = Set(versions.compactMap { $0.scalar?.string }).sorted()
        options["swiftlint_version"] = numbers.count > 1 ? Node(numbers.joined(separator: ", ")) : versions.first
        return options
    }
}
