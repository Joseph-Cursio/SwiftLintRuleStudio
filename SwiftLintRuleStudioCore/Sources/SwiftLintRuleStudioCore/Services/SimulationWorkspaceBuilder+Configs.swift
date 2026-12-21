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

    /// The name a mirrored config gives a file that isn't there.
    nonisolated static let missingConfigName = ".swiftlint-rule-studio-missing.yml"

    /// Loads the root and every nested `.swiftlint.yml`, paired with its path in the
    /// mirror — including configs reached through a symlinked folder, which SwiftLint
    /// applies there. Guarantees a root config exists (seeded from
    /// `baseConfigPath`/`workspace.configPath`, or empty) so the enabled rule always has
    /// somewhere to live.
    ///
    /// A config with nothing in it, or only comments, is mirrored empty: SwiftLint finds it and
    /// looks no further up, so leaving it out would hand its folder a config further up. A root
    /// config SwiftLint can't read it replaces with its defaults, and so does the mirror; any
    /// other it stops on, so the simulation stops too (``MirrorUnsupportedSetupError``).
    func loadConfigs(
        of plan: WorkspaceMirrorPlan,
        for workspace: Workspace,
        baseConfigPath: URL?
    ) throws -> LoadedConfigs {
        var entries: [SimulationWorkspace.ConfigEntry] = []
        var customRuleIds: Set<String> = []
        var haveRoot = false
        let rootPrefix = plan.lintRoot + "/"

        for file in plan.configs {
            // Relative to the lint root; a config beside it, outside the workspace, climbs out.
            let relative = file.path.hasPrefix(rootPrefix)
                ? String(file.path.dropFirst(rootPrefix.count))
                : WorkspaceMirrorPlan.relative(from: plan.lintRoot, to: file.path)
            let isRoot = relative == ConfigTreeDiscovery.configFileName
            // The seed below stands in for an unreadable root config.
            guard var config = try Self.read(file, isRoot: isRoot) else { continue }
            Self.prepare(&config, readFrom: file.source)
            customRuleIds.formUnion(RawConfigKeys.read(file.source)?.customRuleIds ?? [])
            if isRoot {
                haveRoot = true
            }
            let isRootConfiguration = isRoot || plan.referencedConfigPaths.contains(file.path)
            if isRootConfiguration {
                Self.keepMissingReferencesMissing(in: &config, pulledIn: isRoot ? nil : file, plan: plan)
                try Self.mirrorExclusions(in: &config, pulledIn: isRoot ? nil : file, plan: plan)
            }
            // A repeated one SwiftLint takes for a nested config, and reads no paths from.
            entries.append(.init(
                relativePath: relative,
                original: config,
                isRootConfiguration: isRootConfiguration || plan.repeatedConfigPaths.contains(file.path),
                baseline: Self.baseline(of: config)
            ))
        }

        if !haveRoot {
            var seed = seedRootConfig(baseConfigPath: baseConfigPath, workspace: workspace)
            if let source = rootConfigFile(for: workspace, baseConfigPath: baseConfigPath) {
                Self.prepare(&seed, readFrom: source)
                customRuleIds.formUnion(RawConfigKeys.read(source)?.customRuleIds ?? [])
            }
            Self.keepMissingReferencesMissing(in: &seed, pulledIn: nil, plan: plan)
            try Self.mirrorExclusions(in: &seed, pulledIn: nil, plan: plan)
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

    /// The config `file` holds; empty for one with nothing in it, nil for a root config SwiftLint
    /// can't read. Any other it can't read SwiftLint stops on, and so does the simulation.
    private static func read(
        _ file: WorkspaceMirrorPlan.File,
        isRoot: Bool
    ) throws -> YAMLConfigurationEngine.YAMLConfig? {
        do {
            return try YAMLConfigurationEngine.loadConfig(at: file.source)
        } catch {
            if isRoot { return nil }
            throw MirrorUnsupportedSetupError(
                reason: "SwiftLint can't read the configuration at \(file.source.path) "
                    + "(\(error.localizedDescription)), and stops on it."
            )
        }
    }

    /// Readies a config read from `source` for the mirror:
    /// - drops `write_baseline`, which would have a simulation overwrite the user's baseline
    ///   when the path is absolute, and write one nobody reads when it isn't;
    /// - points `baseline` at the user's file, by its absolute path — SwiftLint only reads it —
    ///   until each rule's write puts a copy of it in the mirror (see ``MirrorBaseline``).
    static func prepare(_ config: inout YAMLConfigurationEngine.YAMLConfig, readFrom source: URL) {
        config.passthroughNodes["write_baseline"] = nil
        config.keyOrder.removeAll { $0 == "write_baseline" }
        if let baseline = config.passthroughNodes["baseline"]?.string, !baseline.hasPrefix("/") {
            // SwiftLint reads it relative to the config's own folder.
            let original = source.deletingLastPathComponent().appendingPathComponent(baseline).standardizedFileURL
            config.passthroughNodes["baseline"] = Node(original.path)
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
        let folder = pulledIn?.source.deletingLastPathComponent() ?? URL(fileURLWithPath: plan.workspaceRoot)
        for key in ["parent_config", "child_config"] {
            // What an environment variable names can't be told, so one with that stays.
            guard let reference = config.passthroughNodes[key]?.string, !reference.contains("${") else { continue }
            let file = folder.appendingPathComponent(reference).standardizedFileURL
            guard !FileManager.default.fileExists(atPath: file.path) else { continue }
            let folders = reference.split(separator: "/").dropLast().map(String.init)
            config.passthroughNodes[key] = Node((folders + [Self.missingConfigName]).joined(separator: "/"))
        }
    }

    /// Writes a root configuration's `excluded` entries to name in the mirror what they name in
    /// the workspace; see ``MirrorPaths/mirroredExclusion(_:base:mirrorBase:anchor:outsideFolders:)``.
    /// The root config's are read relative to the workspace, and those of a config it pulls in,
    /// `pulledIn`, relative to that config's folder.
    static func mirrorExclusions(
        in config: inout YAMLConfigurationEngine.YAMLConfig,
        pulledIn: WorkspaceMirrorPlan.File?,
        plan: WorkspaceMirrorPlan
    ) throws {
        let base = pulledIn?.source.deletingLastPathComponent().path ?? plan.workspaceRoot
        let mirrorBase = pulledIn.map { $0.path.split(separator: "/").dropLast().joined(separator: "/") }
            ?? plan.lintRoot
        config.excluded = try config.excluded?.map { entry in
            try MirrorPaths.mirroredExclusion(
                entry,
                base: base,
                mirrorBase: mirrorBase,
                anchor: plan.anchor,
                outsideFolders: plan.externalFolders
            )
        }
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
