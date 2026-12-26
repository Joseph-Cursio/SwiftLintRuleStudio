//
//  ConfigTree.swift
//  SwiftLintRuleStudio
//
//  Data model for the workspace's nested `.swiftlint.yml` configuration tree.
//  SwiftLint merges a `.swiftlint.yml` in a subdirectory with the root config and
//  applies it to files beneath that directory, down to the next nested config. The GUI historically saw only the
//  root config; these types make the whole tree first-class so it can be shown,
//  inspected, and edited. See docs/nested-config-visibility.md.
//

import Foundation

/// The parsed representation of a `.swiftlint.yml`, as produced by
/// ``YAMLConfigurationEngine``. Aliased here so the config-tree types can refer
/// to it without the nested-type spelling.
public typealias YAMLConfig = YAMLConfigurationEngine.YAMLConfig

/// A summary of what a single `.swiftlint.yml` *declares on its own* — not the
/// resolved/merged view (that is the resolved-config inspector's job). Drives
/// the per-node "what it changes" badge in the Config Tree.
public struct ConfigSummary: Sendable {
    /// Count of entries under `disabled_rules`, leaving out `all`, which names no rule there.
    nonisolated public let disabledRuleCount: Int
    /// Count of entries under `opt_in_rules`.
    nonisolated public let optInRuleCount: Int
    /// Count of entries under `analyzer_rules`.
    nonisolated public let analyzerRuleCount: Int
    /// Count of rules given an explicit configuration (severity/params).
    nonisolated public let configuredRuleCount: Int
    /// `only_rules` whitelist, if present. When set, this layer hard-resets the
    /// active rule set for its subtree. An empty list is none, as SwiftLint reads it.
    nonisolated public let onlyRules: [String]?
    /// Whether the config sets `excluded:`.
    nonisolated public let setsExcluded: Bool
    /// Whether the config sets `included:`.
    nonisolated public let setsIncluded: Bool
    /// Whether the config sets `reporter:`.
    nonisolated public let setsReporter: Bool
    /// Whether `opt_in_rules` has `all`, for every opt-in rule, among its entries.
    nonisolated public let optsInEveryRule: Bool
    /// Whether `analyzer_rules` has `all`, for every analyzer rule, among its entries.
    nonisolated public let turnsOnEveryAnalyzerRule: Bool

    nonisolated public init(
        disabledRuleCount: Int,
        optInRuleCount: Int,
        analyzerRuleCount: Int,
        configuredRuleCount: Int,
        onlyRules: [String]?,
        setsExcluded: Bool,
        setsIncluded: Bool,
        setsReporter: Bool,
        optsInEveryRule: Bool = false,
        turnsOnEveryAnalyzerRule: Bool = false
    ) {
        self.disabledRuleCount = disabledRuleCount
        self.optInRuleCount = optInRuleCount
        self.analyzerRuleCount = analyzerRuleCount
        self.configuredRuleCount = configuredRuleCount
        self.onlyRules = onlyRules
        self.setsExcluded = setsExcluded
        self.setsIncluded = setsIncluded
        self.setsReporter = setsReporter
        self.optsInEveryRule = optsInEveryRule
        self.turnsOnEveryAnalyzerRule = turnsOnEveryAnalyzerRule
    }

    /// An empty summary — used when a config could not be parsed.
    nonisolated public static let empty = Self(
        disabledRuleCount: 0,
        optInRuleCount: 0,
        analyzerRuleCount: 0,
        configuredRuleCount: 0,
        onlyRules: nil,
        setsExcluded: false,
        setsIncluded: false,
        setsReporter: false
    )

    /// Whether the config declares an `only_rules` whitelist.
    nonisolated public var declaresOnlyRules: Bool { onlyRules != nil }

    /// Total number of rule-affecting declarations (disabled + opt-in + analyzer
    /// + explicitly-configured).
    nonisolated public var declaredRuleChangeCount: Int {
        disabledRuleCount + optInRuleCount + analyzerRuleCount + configuredRuleCount
    }

    /// A config file that exists but changes nothing — often an accidental
    /// leftover ("Config present, no rule changes" in the doc's design).
    nonisolated public var declaresNoChanges: Bool {
        declaredRuleChangeCount == 0 && onlyRules == nil
            && !setsExcluded && !setsIncluded && !setsReporter
    }
}

/// Where a ``DiscoveredConfig`` was found.
nonisolated public enum ConfigOrigin: Sendable, Equatable {
    /// A `.swiftlint.yml` in one of the workspace's folders.
    case workspaceFolder
    /// A file the root config pulls in with `parent_config` or `child_config` that
    /// isn't one of the workspace's `.swiftlint.yml` files: one outside the
    /// workspace, as a package's `parent_config: ../../.swiftlint.yml` is, or one
    /// under another name.
    case referencedFile
    /// A config the root config pulls in by URL. SwiftLint fetches it when it lints
    /// and keeps a copy in the workspace; that copy is what's read here.
    case remote
}

/// A SwiftLint configuration discovered for the workspace, with its parsed
/// contents and where it sits: a `.swiftlint.yml` in one of its folders, or a
/// config the root config pulls in from elsewhere (see ``origin``).
public struct DiscoveredConfig: Identifiable, Sendable {
    /// Absolute path to the config file. For a remote config, its URL.
    nonisolated public let configPath: URL
    /// The directory this config governs (the file's parent directory). SwiftLint
    /// reads the paths a config names relative to it; for a remote config, that is
    /// the folder of the config that pulled it in.
    nonisolated public let directoryPath: URL
    /// Path of the config file relative to the workspace root, e.g.
    /// `Tests/.swiftlint.yml`. The root config is `.swiftlint.yml`; one outside the
    /// workspace climbs out of it (`../../.swiftlint.yml`), and a remote one is its
    /// URL.
    nonisolated public let relativePath: String
    /// Directory depth below the workspace root. The root config is `0`, and so is
    /// a config found by reference rather than in a workspace folder.
    nonisolated public let depth: Int
    /// Whether this config sits at the workspace root.
    nonisolated public let isRoot: Bool
    /// The path of the config in the nearest folder above this one, or `nil` for
    /// the top-most discovered config. It is this config's parent in the Config
    /// Tree, not a layer it builds on: SwiftLint merges a nested config onto the
    /// root config alone, so beneath this config's folder a nested parent doesn't
    /// apply at all.
    nonisolated public let parentID: URL?
    /// The parsed configuration, or `nil` if it failed to parse.
    nonisolated public let config: YAMLConfig?
    /// A human-readable parse error, when `config` is `nil`.
    nonisolated public let parseError: String?
    /// What this config declares on its own.
    nonisolated public let summary: ConfigSummary
    /// This config's place in the chain of configs the root config pulls in with
    /// `parent_config` and `child_config`, counted from the root: `-1` for the
    /// root's `parent_config`, `-2` for that config's own, `1` for the root's
    /// `child_config`, and so on. `nil` for the root and for every config the root
    /// doesn't pull in.
    ///
    /// SwiftLint builds the root configuration from that chain, merged from the
    /// furthest parent down to the last child, and applies it in every folder; its
    /// search for a file's nested config passes over the configs in it.
    nonisolated public let rootGraphPosition: Int?
    /// Whether this is one of the workspace's own `.swiftlint.yml` files or a
    /// config the root pulls in from elsewhere.
    nonisolated public let origin: ConfigOrigin
    /// Whether SwiftLint fails on this file too: it can't be opened, or isn't YAML. In
    /// the root graph that costs the whole root configuration (see
    /// ``ConfigTree/unreadableRootConfigs``). Narrower than ``parseError``, which is
    /// also set for YAML that holds no mapping: SwiftLint reads that as an empty config.
    nonisolated public let failsInSwiftLint: Bool

    /// A config's identity is where it is.
    ///
    /// This was a freshly minted `UUID`, which made `ConfigTreeDiscovery.discover(in:)` a function
    /// of more than the directory tree: two calls over an unchanged workspace produced results that
    /// were structurally identical and compared unequal, so no law could be stated about discovery
    /// and every row handed to SwiftUI on a refresh was a new identity for a row that had not
    /// changed.
    ///
    /// The path was already doing this work everywhere else — configs are enumerated in path order,
    /// parents are resolved by comparing path components, and the minted id was only ever used to
    /// tell one config from another, which the path does. A second identity is one that has to be
    /// kept in agreement with the first.
    nonisolated public var id: URL { configPath }

    nonisolated public init(
        configPath: URL,
        directoryPath: URL,
        relativePath: String,
        depth: Int,
        isRoot: Bool,
        parentID: URL?,
        config: YAMLConfig?,
        parseError: String?,
        summary: ConfigSummary,
        rootGraphPosition: Int? = nil,
        origin: ConfigOrigin = .workspaceFolder,
        failsInSwiftLint: Bool = false
    ) {
        self.configPath = configPath
        self.directoryPath = directoryPath
        self.relativePath = relativePath
        self.depth = depth
        self.isRoot = isRoot
        self.parentID = parentID
        self.config = config
        self.parseError = parseError
        self.summary = summary
        self.rootGraphPosition = rootGraphPosition
        self.origin = origin
        self.failsInSwiftLint = failsInSwiftLint
    }

    /// Short label for the UI: `root`, the governed folder's name (`Tests`), or,
    /// for a config the root pulls in from elsewhere, its path from the workspace
    /// (`../../.swiftlint.yml`) or its URL — it has no folder in the workspace to be
    /// named for.
    nonisolated public var displayName: String {
        if isRoot { return "root" }
        return origin == .workspaceFolder ? directoryPath.lastPathComponent : relativePath
    }

    /// A remote config SwiftLint hasn't fetched into the workspace yet, so what it
    /// sets can't be read. SwiftLint fetches it when it next lints.
    nonisolated public var isAwaitingFetch: Bool {
        guard origin == .remote, case .none = config else { return false }
        return parseError == nil
    }

    /// A nested config that sets `excluded:`/`included:` — which SwiftLint
    /// **ignores** outside the root config. This is the "excluded trap" from the
    /// doc: the developer thinks they excluded a file, but it is still linted.
    /// A config the root pulls in is part of the root configuration, whose
    /// `excluded`/`included` SwiftLint merges from every config in it.
    nonisolated public var hasIneffectiveExclusions: Bool {
        !isRoot && rootGraphPosition == nil && (summary.setsExcluded || summary.setsIncluded)
    }
}

/// The full set of `.swiftlint.yml` configs discovered in a workspace, linked
/// into a parent/child hierarchy by directory nesting, and the configs its root
/// config pulls in from elsewhere.
public struct ConfigTree: Sendable {
    /// The workspace root the tree was discovered from.
    nonisolated public let workspaceRoot: URL
    /// Every `.swiftlint.yml` in the workspace's folders, sorted by path (root first).
    nonisolated public let configs: [DiscoveredConfig]
    /// The configs the root config pulls in that aren't among ``configs``: files
    /// outside the workspace or under another name, and remote configs. Ordered
    /// as SwiftLint merges them, each with its ``DiscoveredConfig/rootGraphPosition``.
    nonisolated public let referencedConfigs: [DiscoveredConfig]
    /// What keeps SwiftLint from using ``rootGraph`` though it can read every config in it: how they name each
    /// other, or what one of them holds.
    nonisolated let rootProblem: RootConfigurationProblem?
    /// See ``RootConfigGraph/rootAloneCause``.
    nonisolated let rootAloneCause: RootConfigAloneCause?

    nonisolated public init(
        workspaceRoot: URL,
        configs: [DiscoveredConfig],
        referencedConfigs: [DiscoveredConfig] = []
    ) {
        self.init(
            workspaceRoot: workspaceRoot,
            configs: configs,
            referencedConfigs: referencedConfigs,
            rootProblem: nil
        )
    }

    nonisolated init(
        workspaceRoot: URL,
        configs: [DiscoveredConfig],
        referencedConfigs: [DiscoveredConfig],
        rootProblem: RootConfigurationProblem?,
        rootAloneCause: RootConfigAloneCause? = nil
    ) {
        self.workspaceRoot = workspaceRoot
        self.configs = configs
        self.referencedConfigs = referencedConfigs
        self.rootProblem = rootProblem
        self.rootAloneCause = rootAloneCause
    }

    /// The config at the workspace root, if one exists.
    nonisolated public var rootConfig: DiscoveredConfig? {
        configs.first(where: \.isRoot)
    }

    /// All configs below the workspace root.
    nonisolated public var nestedConfigs: [DiscoveredConfig] {
        configs.filter { !$0.isRoot }
    }

    /// The root config and the configs it pulls in with `parent_config` and
    /// `child_config`, from the workspace or elsewhere, in the order SwiftLint
    /// merges them into the root configuration: the furthest parent first, the
    /// last child last. Empty when the workspace has no root config.
    nonisolated public var rootGraph: [DiscoveredConfig] {
        (configs + referencedConfigs)
            .filter { $0.isRoot || $0.rootGraphPosition != nil }
            .sorted { ($0.rootGraphPosition ?? 0) < ($1.rootGraphPosition ?? 0) }
    }

    /// The configs of ``rootGraph`` SwiftLint fails on. One is enough for SwiftLint to
    /// drop the root configuration altogether, the configs it can read included, and
    /// fall back to its default configuration, with a warning.
    nonisolated public var unreadableRootConfigs: [DiscoveredConfig] {
        rootGraph.filter(\.failsInSwiftLint)
    }

    /// Whether SwiftLint applies the root config and the configs it pulls in, rather
    /// than its defaults in their place: it does unless it fails on one of them (see
    /// ``unreadableRootConfigs``) or refuses them. When it refuses them on some runs only, this
    /// says it applies them.
    nonisolated public var appliesRootConfiguration: Bool {
        unreadableRootConfigs.isEmpty && rootProblem?.dropsOnEveryRun != true
    }

    /// Whether SwiftLint applies the root config all the same where it drops the root configuration, as it does a
    /// folder's: onto its defaults, and only the rules and their settings, not what it pulls in or its `excluded`,
    /// and not where a folder has a config of its own. It does in a workspace under `/private`, such as one in `/tmp`,
    /// and in one opened through a symlink, unless something in the root config itself is wrong.
    nonisolated public var appliesRootConfigAlone: Bool {
        rootAloneCause != nil && !appliesRootConfiguration
    }

    /// Whether the workspace has no `.swiftlint.yml` at all.
    nonisolated public var isEmpty: Bool { configs.isEmpty }

    /// The immediate children of a config (configs whose parent is `parent`).
    nonisolated public func children(of parent: DiscoveredConfig) -> [DiscoveredConfig] {
        configs.filter { $0.parentID == parent.id }
    }

    /// Nested configs that set `excluded`/`included` to no effect — the cases
    /// worth flagging to the developer (see ``DiscoveredConfig/hasIneffectiveExclusions``).
    nonisolated public var configsWithIneffectiveExclusions: [DiscoveredConfig] {
        configs.filter(\.hasIneffectiveExclusions)
    }
}
