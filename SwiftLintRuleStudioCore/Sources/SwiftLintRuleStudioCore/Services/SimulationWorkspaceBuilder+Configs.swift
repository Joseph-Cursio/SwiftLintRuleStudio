//
//  SimulationWorkspaceBuilder+Configs.swift
//  SwiftLintRuleStudio
//
//  Reading the configs a mirror holds, ready to be written with a rule enabled.
//

import Foundation
import Yams

extension SimulationWorkspaceBuilder {
    /// A mirror's configs, read, and the custom rules they define.
    struct LoadedConfigs {
        let entries: [SimulationWorkspace.ConfigEntry]
        let customRuleIds: Set<String>
    }

    /// The name a mirrored config gives a file that isn't there, which it names under `key`.
    ///
    /// Each key has its own, as SwiftLint takes one file named as both parent and child for a cycle. No more
    /// are needed: a missing file names no other, so of all the configs SwiftLint puts in a line only the
    /// first can be a missing parent, and only the last a missing child.
    nonisolated static func missingConfigName(for key: String) -> String {
        ".swiftlint-rule-studio-missing-\(key).yml"
    }

    /// Loads the root and every nested `.swiftlint.yml`, paired with its path in the
    /// mirror — including configs reached through a symlinked folder, which SwiftLint
    /// applies there. Guarantees a root config exists (seeded from
    /// `baseConfigPath`/`workspace.configPath`, or empty) so the enabled rule always has
    /// somewhere to live.
    ///
    /// A config with nothing in it, or only comments, is mirrored empty: SwiftLint finds it and
    /// looks no further up, so leaving it out would hand its folder a config further up. One that the
    /// root config pulls in and SwiftLint can't read it replaces with its defaults, the root config with it,
    /// so turning a rule on there may change nothing. The simulation stops for it
    /// (``MirrorUnsupportedSetupError``), as it has by now for a root config SwiftLint can't read
    /// (``RejectedConfigurationError``). A nested one SwiftLint stops on, but only where it needs it, so
    /// that is mirrored as it is (``UnusableNestedConfig``).
    func loadConfigs(
        of plan: WorkspaceMirrorPlan,
        for workspace: Workspace,
        baseConfigPath: URL?
    ) throws -> LoadedConfigs {
        var entries: [SimulationWorkspace.ConfigEntry] = []
        var customRuleIds: Set<String> = []
        var haveRoot = false

        for file in plan.configs {
            let relative = Self.pathFromLintRoot(of: file, plan: plan)
            let isRoot = relative == ConfigTreeDiscovery.configFileName
            // The seed below stands in for a root config that holds no mapping, which SwiftLint reads as empty.
            let isPulledIn = plan.referencedConfigPaths.contains(file.path)
            if !isRoot, !isPulledIn, let unusable = try Self.unusable(file, plan: plan) {
                entries.append(.init(relativePath: relative, original: .init(), unusable: unusable))
                continue
            }
            guard var config = try Self.read(file, isRoot: isRoot, plan: plan) else { continue }
            Self.prepare(&config, readFrom: file.source, workspaceRoot: plan.workspaceRoot)
            customRuleIds.formUnion(RawConfigKeys.read(file.source)?.customRuleIds ?? [])
            haveRoot = haveRoot || isRoot
            let isRootConfiguration = isRoot || isPulledIn
            if isRootConfiguration {
                try Self.mirrorPaths(in: &config, pulledIn: isRoot ? nil : file, plan: plan)
            }
            // A repeated one SwiftLint takes for a nested config, and reads no paths from.
            entries.append(.init(
                relativePath: relative,
                original: config,
                isRootConfiguration: isRootConfiguration || plan.repeatedConfigPaths.contains(file.path),
                isPulledIn: isPulledIn,
                partlyAppliedSource: plan.partlyAppliedConfigs.contains(file.path) ? file.source.path : nil,
                baseline: Self.baseline(of: config)
            ))
        }
        entries += plan.emptyConfigPaths.map {
            .init(relativePath: WorkspaceMirrorPlan.relative(from: plan.lintRoot, to: $0), original: .init())
        }

        if !haveRoot {
            var seed = seedRootConfig(baseConfigPath: baseConfigPath, workspace: workspace)
            if let source = rootConfigFile(for: workspace, baseConfigPath: baseConfigPath) {
                seed = ConfigTreeDiscovery.knowingLinkedRules(seed, at: source)
                Self.prepare(&seed, readFrom: source, workspaceRoot: plan.workspaceRoot)
                customRuleIds.formUnion(RawConfigKeys.read(source)?.customRuleIds ?? [])
            }
            try Self.mirrorPaths(in: &seed, pulledIn: nil, plan: plan)
            entries.insert(
                .init(
                    relativePath: ConfigTreeDiscovery.configFileName,
                    original: seed,
                    isRootConfiguration: true,
                    baseline: Self.baseline(of: seed)
                ),
                at: 0
            )
        }

        return LoadedConfigs(entries: entries, customRuleIds: customRuleIds)
    }

    /// A config's path relative to the lint root; one beside it, outside the workspace, climbs out.
    private static func pathFromLintRoot(of file: WorkspaceMirrorPlan.File, plan: WorkspaceMirrorPlan) -> String {
        let rootPrefix = plan.lintRoot + "/"
        return file.path.hasPrefix(rootPrefix)
            ? String(file.path.dropFirst(rootPrefix.count))
            : WorkspaceMirrorPlan.relative(from: plan.lintRoot, to: file.path)
    }

    /// The config `file` holds; empty for one with nothing in it or, as SwiftLint reads it, no mapping,
    /// but nil for a root config with none. For one the root config pulls in that can't be read, the
    /// simulation stops.
    ///
    /// The root config knows the rule lists and custom rules of those it pulls in, since Enable goes by them. So
    /// does the root config again at another path, which is the same file. Enable changes none of the others, so they
    /// say in the mirror all they say in the workspace.
    private static func read(
        _ file: WorkspaceMirrorPlan.File,
        isRoot: Bool,
        plan: WorkspaceMirrorPlan
    ) throws -> YAMLConfigurationEngine.YAMLConfig? {
        do {
            guard isRoot || plan.repeatedConfigPaths.contains(file.path) else {
                return try YAMLConfigurationEngine.loadUntouchedConfig(at: file.source)
            }
            let config = try YAMLConfigurationEngine.loadConfig(at: file.source)
            let root = plan.configs.first { pathFromLintRoot(of: $0, plan: plan) == ConfigTreeDiscovery.configFileName }
            return ConfigTreeDiscovery.knowingLinkedRules(config, at: (root ?? file).source)
        } catch {
            if isRoot { return nil }
            if RawConfigKeys.read(file.source) != nil { return .init() }
            throw MirrorUnsupportedSetupError(
                reason: "SwiftLint can't read the configuration at \(file.source.path) "
                    + "(\(error.localizedDescription)), and falls back to its default configuration."
            )
        }
    }

    /// The nested config `file` when SwiftLint can't use it, else nil: also for the root config again, which
    /// Enable repairs. The simulation stops for one that can't be opened, as there is nothing to mirror.
    private static func unusable(
        _ file: WorkspaceMirrorPlan.File,
        plan: WorkspaceMirrorPlan
    ) throws -> UnusableNestedConfig? {
        guard !plan.repeatedConfigPaths.contains(file.path) else { return nil }
        do {
            return try UnusableNestedConfig(at: file.source)
        } catch {
            throw MirrorUnsupportedSetupError(
                reason: "The configuration at \(file.source.path) can't be opened (\(error.localizedDescription)), "
                    + "and SwiftLint stops when it needs it."
            )
        }
    }

    /// Readies a config read from `source` for the mirror:
    /// - drops `write_baseline`, which would have a simulation overwrite the user's baseline
    ///   when the path is absolute, and write one nobody reads when it isn't;
    /// - points `baseline` at the user's file, by its absolute path — SwiftLint only reads it —
    ///   until each rule's write puts a copy of it in the mirror (see ``MirrorBaseline``).
    static func prepare(
        _ config: inout YAMLConfigurationEngine.YAMLConfig,
        readFrom source: URL,
        workspaceRoot: String
    ) {
        let root = URL(fileURLWithPath: workspaceRoot, isDirectory: true)
        config.passthroughNodes["write_baseline"] = nil
        config.keyOrder.removeAll { $0 == "write_baseline" }
        if let baseline = config.passthroughNodes["baseline"]?.string {
            // SwiftLint reads it relative to the config's own folder.
            let folder = source.deletingLastPathComponent()
            let original = LinkedConfigPath.file(baseline, in: folder, workspaceRoot: root)
            config.passthroughNodes["baseline"] = Node(original.path)
        }
    }

    /// Writes a root configuration's paths, all but `baseline`, to name in the mirror what they name in
    /// the workspace; `pulledIn` is as for ``mirrorExclusions(in:pulledIn:plan:)``.
    private static func mirrorPaths(
        in config: inout YAMLConfigurationEngine.YAMLConfig,
        pulledIn: WorkspaceMirrorPlan.File?,
        plan: WorkspaceMirrorPlan
    ) throws {
        let root = URL(fileURLWithPath: plan.workspaceRoot, isDirectory: true)
        let base = pulledIn?.source.deletingLastPathComponent().path ?? plan.workspaceRoot
        let renamed = referencesToRenamedConfigs(in: config, base: base, plan: plan)
        for key in ["parent_config", "child_config"] {
            guard let reference = config.passthroughNodes[key]?.string else { continue }
            let filled = ConfigPathVariables.fill(reference, workspaceRoot: root)
            let path = MirrorPaths.fromFolder(filled, base: base, workspaceRoot: root)
            // Quoted, as a variable's value may be one YAML takes for a number or a date.
            if path != reference { config.passthroughNodes[key] = Node(path, Tag(.str), .doubleQuoted) }
        }
        config.included = config.included?.flatMap { written -> [String] in
            let filled = ConfigPathVariables.fill(written, workspaceRoot: root)
            switch plan.readings.inPrivate?.inclusion(filled, in: pulledIn?.source) {
            case .cancelled: return []
            case .leadsNowhere: return [MirrorScope.absentInclusion]
            case .relative, nil: break
            }
            let paths = plan.readings.dataVolume.paths(of: filled, in: pulledIn?.source) ?? [filled]
            guard !paths.isEmpty else { return [MirrorScope.absentInclusion] }
            return paths.map { path in
                MirrorPaths.mirroredInclusion(
                    path,
                    base: base,
                    workspaceRoot: root,
                    anchor: plan.anchor,
                    outsideFolders: plan.externalFolders
                )
            }
        }
        keepMissingReferencesMissing(in: &config, pulledIn: pulledIn, plan: plan)
        for key in renamed {
            let folders = config.passthroughNodes[key]?.string?.split(separator: "/").dropLast().map(String.init) ?? []
            let path = (folders + [WorkspaceMirrorPlan.pulledInConfigName]).joined(separator: "/")
            config.passthroughNodes[key] = Node(path, Tag(.str), .doubleQuoted)
        }
        try mirrorExclusions(in: &config, pulledIn: pulledIn, plan: plan)
    }

    /// Which of `parent_config` and `child_config` in a config read relative to the folder `base` name one whose copy
    /// has another name (``WorkspaceMirrorPlan/renamedConfigs``).
    private static func referencesToRenamedConfigs(
        in config: YAMLConfigurationEngine.YAMLConfig,
        base: String,
        plan: WorkspaceMirrorPlan
    ) -> [String] {
        let root = URL(fileURLWithPath: plan.workspaceRoot, isDirectory: true)
        return ["parent_config", "child_config"].filter { key in
            guard let reference = config.passthroughNodes[key]?.string else { return false }
            let filled = ConfigPathVariables.fill(reference, workspaceRoot: root)
            let target = MirrorScopeBuilder.Target(
                written: reference,
                config: "",
                base: URL(fileURLWithPath: base).pathComponents,
                parts: MirrorPaths.components(of: MirrorPaths.fromFolder(filled, base: base, workspaceRoot: root))
            )
            return plan.renamedConfigs.contains(target.path)
        }
    }

    /// Names another file in the same folder, one no mirror holds, where a root configuration's
    /// `parent_config` or `child_config` names a file that isn't there. In the mirror there could be
    /// one: the config at the container may be a copy of one from further up. SwiftLint ignores a
    /// missing file, but not that one is named: under `/private` it then matches `excluded` against
    /// other paths. `pulledIn` is as for ``mirrorExclusions(in:pulledIn:plan:)``.
    private static func keepMissingReferencesMissing(
        in config: inout YAMLConfigurationEngine.YAMLConfig,
        pulledIn: WorkspaceMirrorPlan.File?,
        plan: WorkspaceMirrorPlan
    ) {
        let root = URL(fileURLWithPath: plan.workspaceRoot, isDirectory: true)
        let folder = pulledIn?.source.deletingLastPathComponent() ?? root
        for key in ["parent_config", "child_config"] {
            // What a variable the app has no value for names can't be told, so one with that stays.
            guard let reference = config.passthroughNodes[key]?.string,
                  !ConfigPathVariables.remain(in: reference) else { continue }
            let file = LinkedConfigPath.file(reference, in: folder, workspaceRoot: root)
            guard !FileManager.default.fileExists(atPath: file.path) else { continue }
            let folders = reference.split(separator: "/").dropLast().map(String.init)
            config.passthroughNodes[key] = Node((folders + [Self.missingConfigName(for: key)]).joined(separator: "/"))
        }
    }

    /// Writes a root configuration's `excluded` entries to name in the mirror what they name in
    /// the workspace; see ``MirrorPaths/mirroredExclusion(_:base:anchor:outsideFolders:)``. One that names
    /// something in several folders there has an entry for each. Under `/private` each is written as SwiftLint
    /// reads it (see ``MirrorPrivateEntries``).
    /// The root config's are read relative to the workspace, and those of a config it pulls in,
    /// `pulledIn`, relative to that config's folder.
    private static func mirrorExclusions(
        in config: inout YAMLConfigurationEngine.YAMLConfig,
        pulledIn: WorkspaceMirrorPlan.File?,
        plan: WorkspaceMirrorPlan
    ) throws {
        let root = URL(fileURLWithPath: plan.workspaceRoot, isDirectory: true)
        let base = pulledIn?.source.deletingLastPathComponent() ?? root
        config.excluded = try config.excluded?.flatMap { written -> [String] in
            let filled = ConfigPathVariables.fillExclusion(written, workspaceRoot: root)
            let entry = filled.isEmpty ? "." : filled
            let pattern = MirrorPaths.exclusionPattern(written, base: base, workspaceRoot: root)
            guard let privateEntries = plan.readings.inPrivate else {
                return try mirroredExclusions(entry, naming: pattern, base: base.path, plan: plan)
            }
            let asRead = ConfigPathVariables.fill(written, workspaceRoot: root)
            switch privateEntries.exclusion(asRead, in: pulledIn?.source) {
            case .cancelled:
                return []

            case .matchesNothing:
                return [MirrorScope.absentExclusion]

            case .hidden(let hidden):
                // Absolute, or SwiftLint would drop the prefix; the container has another name for each rule.
                let places = try mirroredExclusions(hidden, naming: hidden, base: plan.anchor, plan: plan)
                return places.map { "\(plan.containersFolder)/\(MirrorScope.containerPattern)/\($0)" }

            case .relative:
                // SwiftLint has `${PWD}` with the prefix in the mirror, whether or not it does in the workspace.
                let absolute = pattern + (MirrorPaths.namesFolder(entry) ? "/" : "")
                let named = WorkingDirectoryVariable.starts(entry) ? absolute : entry
                return try mirroredExclusions(named, naming: pattern, base: base.path, plan: plan)
            }
        }
    }

    /// The entries to write for the `excluded` entry `entry`, which names `pattern`, in a config read relative to
    /// the folder `base`.
    private static func mirroredExclusions(
        _ entry: String,
        naming pattern: String,
        base: String,
        plan: WorkspaceMirrorPlan
    ) throws -> [String] {
        let mirrored = try MirrorPaths.mirroredExclusion(
            entry,
            base: base,
            anchor: plan.anchor,
            outsideFolders: plan.externalFolders
        )
        guard plan.excludedPatterns.contains(pattern) else { return [mirrored] }
        let further = try MirrorPaths.furtherExclusions(
            for: entry,
            naming: pattern,
            base: base,
            anchor: plan.anchor,
            copies: plan.outsideCopies
        )
        return [mirrored] + further.filter { $0 != mirrored }
    }

    /// The file a prepared config's `baseline` names.
    private static func baseline(of config: YAMLConfigurationEngine.YAMLConfig) -> URL? {
        config.passthroughNodes["baseline"]?.string.map { URL(fileURLWithPath: $0) }
    }

    private func seedRootConfig(
        baseConfigPath: URL?,
        workspace: Workspace
    ) -> YAMLConfigurationEngine.YAMLConfig {
        if let base = baseConfigPath ?? workspace.configPath,
           fileManager.fileExists(atPath: base.path) {
            if let config = try? YAMLConfigurationEngine.loadConfig(at: base) {
                return config
            }
        }
        return YAMLConfigurationEngine.YAMLConfig()
    }
}
