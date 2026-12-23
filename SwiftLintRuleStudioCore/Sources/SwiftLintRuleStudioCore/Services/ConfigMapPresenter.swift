//
//  ConfigMapPresenter.swift
//  SwiftLintRuleStudio
//
//  Turns a ConfigTree / ResolvedConfiguration into display models for the Config
//  Map UI. Keeping this here (rather than in the app's view model) keeps the
//  presentation logic unit-testable in the Core package.
//

import Foundation

/// Builds Config Map display models from the discovery and resolution engines.
public struct ConfigMapPresenter {
    /// Creates a presenter.
    nonisolated public init() {
        // Declared only to make the initializer public.
    }

    // MARK: - Sparse config tree

    /// Builds the sparse Config Tree rows in pre-order (root, then each child
    /// subtree), indented by position in the *config* tree rather than directory
    /// depth — so a deep config whose nearest ancestor config is the root still
    /// sits one level under it.
    ///
    /// Nesting follows folders, not merging: SwiftLint merges each nested config
    /// onto the root alone. So a row under a nested config's row says which config
    /// it replaces, lest it read as building on it — unless the root pulls that
    /// config in, which makes it part of the root's settings everywhere, as long as
    /// SwiftLint can read them all.
    ///
    /// A config the root pulls in from beyond the workspace's own files has no
    /// folder here to be a row for; the root's row names it instead.
    public func treeRows(for tree: ConfigTree) -> [ConfigTreeRow] {
        var childrenByParent: [URL: [DiscoveredConfig]] = [:]
        var roots: [DiscoveredConfig] = []
        for config in tree.configs {
            if let parentID = config.parentID {
                childrenByParent[parentID, default: []].append(config)
            } else {
                roots.append(config)
            }
        }

        var rows: [ConfigTreeRow] = []
        func visit(_ config: DiscoveredConfig, parent: DiscoveredConfig?, level: Int) {
            let replaced = parent.flatMap { parent in
                parent.isRoot || (parent.rootGraphPosition != nil && tree.appliesRootConfiguration) ? nil : parent
            }
            let pullsIn = config.isRoot ? tree.referencedConfigs.map(\.displayName) : []
            rows.append(Self.row(
                for: config,
                indentLevel: level,
                replacing: replaced,
                pullsIn: pullsIn,
                isNotInEffect: config.isRoot && !tree.appliesRootConfiguration
            ))
            let children = (childrenByParent[config.id] ?? [])
                .sorted { $0.relativePath < $1.relativePath }
            for child in children {
                visit(child, parent: config, level: level + 1)
            }
        }
        for root in roots.sorted(by: { $0.relativePath < $1.relativePath }) {
            visit(root, parent: nil, level: 0)
        }
        return rows
    }

    // MARK: - Resolved-config inspector

    /// Builds the resolved-config inspector content for a folder.
    public func display(for resolved: ResolvedConfiguration, in tree: ConfigTree) -> ResolvedConfigDisplay {
        ResolvedConfigDisplay(
            targetLabel: Self.relativeLabel(of: resolved.targetDirectory, root: tree.workspaceRoot),
            layerChainLabels: resolved.ignoredRootLayers.map { "\($0.displayName) (not in effect)" }
                + resolved.layerChain.map(\.displayName),
            ruleRows: Self.ruleRows(for: resolved),
            onlyRulesNotice: Self.onlyRulesNotice(for: resolved),
            excludedNotice: Self.excludedNotice(for: resolved),
            inheritsNotice: Self.inheritsNotice(for: resolved, in: tree),
            skippedNotice: Self.skippedNotice(for: resolved),
            unreadNotice: Self.unreadNotice(for: resolved, in: tree),
            ignoredRootNotice: Self.ignoredRootNotice(in: tree),
            unknownRulesNotice: resolved.lacksRuleKinds
                ? "SwiftLint's rules aren't loaded, so this may be wrong about which opt-in and analyzer rules are on."
                : nil
        )
    }

    // MARK: - Tree row helpers

    private static func row(
        for config: DiscoveredConfig,
        indentLevel: Int,
        replacing replaced: DiscoveredConfig?,
        pullsIn: [String],
        isNotInEffect: Bool
    ) -> ConfigTreeRow {
        ConfigTreeRow(
            id: config.id,
            displayName: config.displayName,
            relativePath: config.relativePath,
            indentLevel: indentLevel,
            isRoot: config.isRoot,
            badge: badge(for: config),
            hasIneffectiveExclusions: config.hasIneffectiveExclusions,
            hasParseError: config.parseError != nil,
            replaces: replaced?.directoryPath.lastPathComponent,
            pullsIn: pullsIn,
            isNotInEffect: isNotInEffect
        )
    }

    /// A short "what this config changes" badge.
    static func badge(for config: DiscoveredConfig) -> String? {
        if config.parseError != nil { return "parse error" }
        let summary = config.summary
        if summary.declaresOnlyRules {
            // Rules, not entries, as SwiftLint reads the list and the inspector's notice
            // counts it: an alias beside its rule's current name is one rule.
            let count = ruleCount(ofOnlyRulesIn: config)
            return "only \(count) rule\(count == 1 ? "" : "s")"
        }
        var parts: [String] = []
        if summary.disabledRuleCount > 0 { parts.append("-\(summary.disabledRuleCount) disabled") }
        if summary.optsInEveryRule {
            parts.append("+all opt-in")
        } else if summary.optInRuleCount > 0 {
            parts.append("+\(summary.optInRuleCount) opt-in")
        }
        if summary.configuredRuleCount > 0 { parts.append("\(summary.configuredRuleCount) configured") }
        if summary.turnsOnEveryAnalyzerRule {
            parts.append("all analyzer")
        } else if summary.analyzerRuleCount > 0 {
            parts.append("\(summary.analyzerRuleCount) analyzer")
        }
        if parts.isEmpty {
            return summary.declaresNoChanges ? "no rule changes" : "config only"
        }
        return parts.joined(separator: ", ")
    }

    /// How many rules the config's `only_rules` names. `custom_rules` there names each custom rule the file defines,
    /// and none that another file does. A custom rule SwiftLint rejects is no rule.
    private static func ruleCount(ofOnlyRulesIn config: DiscoveredConfig) -> Int {
        var names = Set(RuleKinds.named(in: config.summary.onlyRules))
        let listsCustomRules = names.remove(RuleLists.customRulesId) != nil
        if let lists = config.config.map({ RuleLists($0) }) {
            names.subtract(lists.rejectedCustomRules)
            if listsCustomRules { names.formUnion(lists.customRules) }
        }
        return names.count
    }

    // MARK: - Resolved display helpers

    private static func ruleRows(for resolved: ResolvedConfiguration) -> [ResolvedRuleRow] {
        var rowsByRule: [String: ResolvedRuleRow] = [:]
        for decision in resolved.disabledRules {
            rowsByRule[decision.identifier] = ResolvedRuleRow(
                id: decision.identifier, state: "off (disabled)", setBy: decision.setBy.displayName, detail: nil
            )
        }
        for decision in resolved.optInRules where rowsByRule[decision.identifier] == nil {
            rowsByRule[decision.identifier] = ResolvedRuleRow(
                id: decision.identifier, state: "on (opt-in)", setBy: decision.setBy.displayName, detail: nil
            )
        }
        for decision in resolved.analyzerRules where rowsByRule[decision.identifier] == nil {
            rowsByRule[decision.identifier] = ResolvedRuleRow(
                id: decision.identifier, state: "analyzer", setBy: decision.setBy.displayName, detail: nil
            )
        }
        for decision in resolved.rulesWithoutEffect {
            rowsByRule[decision.identifier] = ResolvedRuleRow(
                id: decision.identifier,
                state: decision.identifier == RuleLists.customRulesId
                    ? "off (no custom rule named)"
                    : "off (defined later)",
                setBy: decision.setBy.displayName,
                detail: nil
            )
        }
        for decision in resolved.rejectedCustomRules {
            rowsByRule[decision.identifier] = ResolvedRuleRow(
                id: decision.identifier, state: "off (invalid settings)", setBy: decision.setBy.displayName, detail: nil
            )
        }
        for configuration in resolved.ruleConfigurations where rowsByRule[configuration.identifier] == nil {
            rowsByRule[configuration.identifier] = ResolvedRuleRow(
                id: configuration.identifier,
                state: state(for: configuration, in: resolved),
                setBy: configuration.setBy.displayName,
                detail: configuration.overridesAncestor
                    ? "overrides \(configuration.previousSetBy?.displayName ?? "ancestor")"
                    : nil
            )
        }
        // In only_rules mode the whitelist is what runs, so each of its rules gets a row.
        for decision in resolved.onlyRules?.rules ?? [] where rowsByRule[decision.identifier] == nil {
            rowsByRule[decision.identifier] = ResolvedRuleRow(
                id: decision.identifier, state: "on (only_rules)", setBy: decision.setBy.displayName, detail: nil
            )
        }
        return rowsByRule.values.sorted { $0.id < $1.id }
    }

    /// The state of a rule that has settings and is in none of the lists but `only_rules`.
    private static func state(
        for rule: ResolvedRuleConfiguration,
        in resolved: ResolvedConfiguration
    ) -> String {
        if resolved.onlyRules?.contains(rule.identifier) == false { return "off (not in only_rules)" }
        if resolved.notOptedInRules.contains(rule.identifier) { return "off (not opted in)" }
        let configuration = rule.configuration
        if let severity = configuration.severity { return severity.rawValue }
        if configuration.enabled == false { return "off (disabled)" }
        if configuration.parameters?.isEmpty == false { return "configured" }
        return "enabled"
    }

    private static func onlyRulesNotice(for resolved: ResolvedConfiguration) -> String? {
        guard let onlyRules = resolved.onlyRules else { return nil }
        let count = onlyRules.count
        let declaredBy = onlyRules.declaredBy.displayName
        return "Only \(count) \(count == 1 ? "rule runs" : "rules run") here — only_rules set by \(declaredBy)."
    }

    /// What the root configuration excludes, each entry with the config that
    /// excludes it: `excluded (root): Generated`, or, from several configs,
    /// `excluded: ../../Pods (../../.swiftlint.yml); Generated (root)`.
    private static func excludedNotice(for resolved: ResolvedConfiguration) -> String? {
        var groups: [(layer: ConfigLayer, paths: [String])] = []
        for entry in resolved.excluded {
            if let last = groups.last, last.layer.id == entry.setBy.id {
                groups[groups.count - 1].paths.append(entry.value)
            } else {
                groups.append((entry.setBy, [entry.value]))
            }
        }
        guard let first = groups.first else { return nil }
        guard groups.count > 1 else {
            return "excluded (\(first.layer.displayName)): \(first.paths.joined(separator: ", "))"
        }
        let named = groups.map { "\($0.paths.joined(separator: ", ")) (\($0.layer.displayName))" }
        return "excluded: \(named.joined(separator: "; "))"
    }

    private static func inheritsNotice(for resolved: ResolvedConfiguration, in tree: ConfigTree) -> String? {
        let targetPath = resolved.targetDirectory.standardizedFileURL.path
        let definesOwnConfig = tree.configs.contains {
            $0.directoryPath.standardizedFileURL.path == targetPath
        }
        guard definesOwnConfig == false else { return nil }
        // The configs the root pulls in are part of the root's settings, not a
        // layer the folder inherits from in their own right, unless SwiftLint ignores
        // the root's: one that applies here then does so as a nested config.
        let rootGraph = tree.appliesRootConfiguration
            ? Set(tree.rootGraph.filter { !$0.isRoot }.map(\.id))
            : []
        let inheritedFrom = resolved.layerChain.last { !rootGraph.contains($0.id) }?.displayName
            ?? "the SwiftLint defaults"
        return "No config in this folder — it inherits from \(inheritedFrom)."
    }

    /// Names the nested configs above the folder that don't apply here. Without it
    /// the chain `root ▸ Deeper` reads as though `Sub`, between them, had been
    /// forgotten rather than passed over.
    private static func skippedNotice(for resolved: ResolvedConfiguration) -> String? {
        guard let nearest = resolved.layerChain.last(where: { !$0.isRoot }),
              let last = resolved.skippedLayers.last else { return nil }
        let names = resolved.skippedLayers.map(\.displayName)
        let skipped = names.count == 1
            ? "\(last.displayName)'s config doesn't"
            : "The configs in \(names.dropLast().joined(separator: ", ")) and \(last.displayName) don't"
        let applied = resolved.layerChain.contains(where: \.isRoot) ? "the root config and " : ""
        return "\(skipped) apply here — SwiftLint applies only \(applied)the nearest nested config, "
            + "\(nearest.displayName)."
    }

    /// Names the configs in the chain, pulled in from beyond the workspace's own
    /// files, whose settings can't be shown: the Config Tree has no row to flag
    /// them on.
    private static func unreadNotice(for resolved: ResolvedConfiguration, in tree: ConfigTree) -> String? {
        let chainIDs = Set(resolved.layerChain.map(\.id))
        let unread = tree.referencedConfigs.filter { chainIDs.contains($0.id) && $0.config == nil }
        guard !unread.isEmpty else { return nil }
        let sentences = unread.map { config in
            config.isAwaitingFetch
                ? "\(config.displayName) isn't shown: SwiftLint fetches it the next time it lints here."
                : "\(config.displayName) couldn't be read, so its settings aren't shown."
        }
        return sentences.joined(separator: " ")
    }

    /// Says that SwiftLint uses its defaults in place of the root config and those it
    /// pulls in, and why. It names the ones SwiftLint fails on: a pulled-in one may have no
    /// row in the Config Tree to flag it on.
    private static func ignoredRootNotice(in tree: ConfigTree) -> String? {
        let names = tree.unreadableRootConfigs.map { $0.isRoot ? "the root config" : $0.displayName }
        let everyConfig = "the root config and every config it pulls in"
        guard let last = names.last else {
            guard let problem = tree.rootProblem else { return nil }
            let ignored = tree.rootGraph.count == 1 ? "the root config" : everyConfig
            // The notice shows as plain text, not as Markdown.
            return "SwiftLint ignores \(ignored)\(problem.dropsOnEveryRun ? "" : " on some runs") and starts from its "
                + "defaults. " + problem.explanation.replacingOccurrences(of: "`", with: "")
        }
        let failing = names.count == 1 ? last : "\(names.dropLast().joined(separator: ", ")) and \(last)"
        let ignored = tree.rootGraph.count == 1 ? "it" : everyConfig
        return "SwiftLint can't read \(failing), so it ignores \(ignored) and starts from its defaults."
    }

    private static func relativeLabel(of directory: URL, root: URL) -> String {
        let rootComponents = root.standardizedFileURL.pathComponents
        let directoryComponents = directory.standardizedFileURL.pathComponents
        guard directoryComponents.count > rootComponents.count else { return "root" }
        return directoryComponents.suffix(from: rootComponents.count).joined(separator: "/")
    }
}
