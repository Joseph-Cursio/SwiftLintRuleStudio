//
//  YAMLConfigurationEngine.swift
//  SwiftLintRuleStudio
//
//  Created for YAML configuration editing with comment preservation
//

import Foundation
import LintStudioCore
import Yams

/// Service for safely editing SwiftLint YAML configuration files
/// with comment preservation and validation
public class YAMLConfigurationEngine {

    // MARK: - Types

    /// Represents a YAML configuration with preserved comments
    public struct YAMLConfig: Equatable {
        /// Rule configurations keyed by rule identifier
        public var rules: [String: RuleConfiguration]
        /// Paths to include in analysis
        public var included: [String]?
        /// Paths to exclude from analysis
        public var excluded: [String]?
        /// The reporter format
        public var reporter: String?
        /// Rules to disable
        public var disabledRules: [String]?
        /// Opt-in rules to enable
        public var optInRules: [String]?
        /// Analyzer rules to enable
        public var analyzerRules: [String]?
        /// Only these rules will be active
        public var onlyRules: [String]?

        // `warning_threshold`, `strict` and `lenient` are deliberately absent
        // from the model. The engine neither parses nor emits them: they ride
        // through ``passthroughNodes`` verbatim, which is what preserves them in
        // a user's file. They were once declared here and were dead on both
        // paths — always nil after a parse, never written by a serialize — so
        // setting one was a silent no-op. Read them from `passthroughNodes` if
        // they are ever needed.

        // Comment preservation
        /// Preserved comments mapped by YAML key path
        public var comments: [String: String] = [:]
        /// Preserved ordering of top-level YAML keys
        public var keyOrder: [String] = []

        /// Top-level keys the engine does not model (e.g. `custom_rules`,
        /// `warning_threshold`), preserved verbatim as their parsed YAML nodes so
        /// that editing and re-saving a config never silently drops them.
        var passthroughNodes: [String: Node] = [:]

        /// The lists, and the reporter, whose value SwiftLint can't read, so ignores: a list with a
        /// date in it, or one with every entry commented out. The field for each is nil, and a save
        /// writes these back as they were unless it has a value by then.
        var unreadNodes: [String: Node] = [:]

        /// Rule keys whose value was a bare integer scalar (`line_length: 120`,
        /// sugar for `warning: 120`). The value *is* parsed into ``rules`` so the
        /// app understands it; this set records the shorthand so serialization
        /// re-emits the scalar form instead of expanding it to a mapping.
        var scalarShorthandRules: Set<String> = []

        /// The rules whose settings are a block with nothing in it, or only `enabled`: `rules` has the same for them
        /// as for `identifier_name: true`, which SwiftLint can't read.
        var emptyBlockRules: Set<String> = []

        /// The `severity` in a rule's block where it is written otherwise than `rules` has it: with a capital letter,
        /// or something that is no severity, such as `3`, for which `rules` has none. See ``writtenSeverity(of:)``.
        var writtenSeverities: [String: AnyCodable] = [:]

        /// The `enabled` in the block of a rule that reads every key there, such as `file_header`. SwiftLint rejects
        /// the block for it, so a save keeps it until the rule gets other settings. Any other rule ignores it, and a
        /// save leaves it out. With `enabled: false`, the app takes the rule to be off and a save leaves the block out.
        var writtenSwitches: [String: AnyCodable] = [:]

        /// The lists written as one string (`excluded: Pods`), which SwiftLint reads as a list of one. A
        /// save writes each that way again, as long as it has one entry.
        var singleStringLists: Set<String> = []

        /// The lists written as a `!!set`, which SwiftLint reads as a list. A save writes each that way again, as long
        /// as it has the same entries.
        var writtenSets: [String: YAMLTaggedValue] = [:]

        /// The names of the custom rules that the configs this file pulls in define, which its lists can
        /// name as they can its own. Not in the file itself, so a parse leaves it empty, and nothing writes
        /// it: ``ConfigTreeDiscovery/loadConfigKnowingLinkedRules(at:)`` fills it in.
        var linkedCustomRuleIds: Set<String> = []

        /// What the configs this file pulls in say about which rules run. Like ``linkedCustomRuleIds``, it
        /// isn't in the file itself.
        var linkedRules = LinkedRuleLists()

        /// What the configs this file pulls in set besides. Not in the file itself either.
        var linkedSettings = LinkedSettings()

        /// Create an empty YAML configuration
        public init() {
            self.rules = [:]
            self.included = nil
            self.excluded = nil
            self.reporter = nil
            self.disabledRules = nil
            self.optInRules = nil
            self.analyzerRules = nil
            self.onlyRules = nil
        }

        /// Every rule the configuration names: the rule configurations and the
        /// four rule lists.
        ///
        /// The one enumeration of the family. It was spelled out by hand in four
        /// places, and two of them had dropped members: import validation omitted
        /// `analyzerRules`, so a config defining only analyzer rules was warned
        /// that it defined none, and the health check's deprecated-rule scan
        /// omitted `analyzerRules` and `onlyRules`.
        public var ruleIds: Set<String> {
            Set(rules.keys)
                .union(disabledRules ?? [])
                .union(optInRules ?? [])
                .union(analyzerRules ?? [])
                .union(onlyRules ?? [])
        }
    }

    /// Represents a diff between two configurations
    public struct ConfigDiff: Identifiable {
        public let id = UUID()
        /// Rule keys added to, removed from, or changed in the per-rule settings blocks.
        /// These miss every change made through a rule list such as `opt_in_rules`;
        /// ``changes`` covers those.
        public let addedRules: [String]
        public let removedRules: [String]
        public let modifiedRules: [String]
        public let before: String
        public let after: String
        /// What the change does to SwiftLint, when the diff was built from two parsed
        /// configurations.
        public let changes: ConfigChangeSummary?
        /// What each side knows of the configs it pulls in, which its text doesn't say.
        var links = (before: YAMLConfig(), after: YAMLConfig())
        /// The two sides as ``changes`` was worked out from them, where that isn't ``before`` and ``after``.
        var summarized: (before: String, after: String)?

        public var hasChanges: Bool {
            !addedRules.isEmpty || !removedRules.isEmpty || !modifiedRules.isEmpty
                || changes?.isEmpty == false
        }

        public init(
            addedRules: [String],
            removedRules: [String],
            modifiedRules: [String],
            before: String,
            after: String,
            changes: ConfigChangeSummary? = nil
        ) {
            self.addedRules = addedRules
            self.removedRules = removedRules
            self.modifiedRules = modifiedRules
            self.before = before
            self.after = after
            self.changes = changes
        }
    }

    // MARK: - Properties

    /// Path to the `.swiftlint.yml` configuration file
    public let configPath: URL
    /// Where ``save(config:createBackup:)`` keeps the backup it takes first.
    public let backups: ConfigBackupStore
    /// The original file content before modifications
    public var originalContent: String = ""
    /// The current in-memory configuration state
    public var currentConfig = YAMLConfig()

    // MARK: - Initialization

    /// Initialize the engine with the path to a `.swiftlint.yml` file
    public init(configPath: URL, backups: ConfigBackupStore = .standard) {
        self.configPath = configPath
        self.backups = backups
    }

    // MARK: - Loading

    /// Load configuration from file, with what the configs it pulls in say about its rules.
    public func load() throws {
        guard FileManager.default.fileExists(atPath: configPath.path) else {
            // File doesn't exist, start with empty config
            currentConfig = YAMLConfig()
            originalContent = ""
            return
        }

        // Read raw content for comment preservation
        originalContent = try String(contentsOf: configPath, encoding: .utf8)

        // Everything past reading the file is pure — see `parse(_:)`.
        currentConfig = try ConfigTreeDiscovery.knowingLinkedRules(Self.parse(originalContent), at: configPath)
    }

    /// Read and parse the configuration at `url`, without an engine.
    ///
    /// The three-line dance this replaces — construct an engine at a path, `load()`, then
    /// `getConfig()` and throw the engine away — was written at fourteen call sites, and at
    /// several of them the path was a temporary file created for the purpose. The engine has
    /// exactly one piece of stored state, `configPath`, and callers that only want the parsed
    /// contents of a file they already have were carrying an object to hold it.
    ///
    /// Two lines here, and only the first has an effect. Everything after `String(contentsOf:)`
    /// is `parse(_:)`, which is total and pure, and which round-trip property laws already
    /// cover — `parse(serialize(config)) == config` and its ordering companion.
    ///
    /// A missing file yields an empty configuration rather than throwing, matching `load()`.
    /// That is load-bearing: `ConfigTreeDiscovery` walks a directory tree and expects to be
    /// told "nothing here" rather than to fail.
    public static func loadConfig(at url: URL) throws -> YAMLConfig {
        guard FileManager.default.fileExists(atPath: url.path) else { return YAMLConfig() }
        return try parse(String(contentsOf: url, encoding: .utf8))
    }

    /// Get current configuration
    public func getConfig() -> YAMLConfig {
        currentConfig
    }

    /// Update configuration (doesn't save to disk)
    public func updateConfig(_ config: YAMLConfig) {
        currentConfig = config
    }

    // MARK: - Saving

    /// Generate diff between current and proposed configuration.
    ///
    /// A forwarder onto `diff(from:to:)`, kept because `YAMLConfigurationEngineProtocol`
    /// requires it and the two view models that depend on that protocol call it this way.
    public func generateDiff(proposedConfig: YAMLConfig) -> ConfigDiff {
        Self.diff(from: currentConfig, to: proposedConfig, savedTo: configPath)
    }

    /// The difference between two configurations, each written out anew, so without most of its comments. For a
    /// change to be saved, ``diff(from:to:savedTo:keepingLayoutOf:)`` shows those too.
    ///
    /// A total function of its two arguments: no file, no engine, no order dependence beyond
    /// which side is "before". It read one stored property, `currentConfig`, which every
    /// caller had loaded a moment earlier and could pass instead.
    public static func diff(from current: YAMLConfig, to proposed: YAMLConfig) -> ConfigDiff {
        let currentRules = Set(current.rules.keys)
        let proposedRules = Set(proposed.rules.keys)

        let addedRules = Array(proposedRules.subtracting(currentRules))
        let removedRules = Array(currentRules.subtracting(proposedRules))
        let modifiedRules = currentRules.intersection(proposedRules).filter { ruleId in
            current.rules[ruleId] != proposed.rules[ruleId]
        }
        let before = (try? serialize(current)) ?? ""
        let after = (try? serialize(proposed)) ?? ""

        var diff = ConfigDiff(
            addedRules: addedRules.sorted(),
            removedRules: removedRules.sorted(),
            modifiedRules: Array(modifiedRules).sorted(),
            before: before,
            after: after,
            // From what's written, not the in-memory configs: a setting the serializer drops,
            // such as `enabled: false` on a rule, changes nothing SwiftLint will see.
            changes: ConfigChangeSummary(
                from: (try? parse(before))?.knowingLinks(of: current) ?? current,
                to: (try? parse(after))?.knowingLinks(of: proposed) ?? proposed
            )
        )
        diff.links = (current, proposed)
        return diff
    }

    /// Validate configuration before saving.
    ///
    /// Reads no engine state and never did — it is a predicate on the configuration, spelled
    /// as an instance method. Kept as a forwarder for the protocol.
    public func validate(_ config: YAMLConfig) throws {
        try Self.validated(config)
    }

    /// Throws unless every severity is `warning` or `error`, and SwiftLint would accept the
    /// rule lists. An empty path in `included` or `excluded` is fine: to SwiftLint it is the
    /// config's own folder.
    ///
    /// Every save runs this, so no writer can produce the issue #83 file. It refuses rather
    /// than repairs: a conflict already on disk is fixed through the previewed
    /// `normalizedRuleLists()` that the app's warning banner offers, or by a change that itself
    /// empties the list that clashes, never as a side effect of an unrelated edit.
    public static func validated(_ config: YAMLConfig) throws {
        if config.hasOnlyRulesConflict {
            throw YAMLConfigError.onlyRulesConflict
        }

        // Check for invalid rule IDs (basic validation)
        // More comprehensive validation can be added later

        // Validate severity values
        for (ruleId, ruleConfig) in config.rules {
            if let severity = ruleConfig.severity {
                if severity != .warning, severity != .error {
                    throw YAMLConfigError.invalidSeverity(ruleId: ruleId, severity: severity.rawValue)
                }
            }
        }
    }

    /// The text whose comments, blank lines and ordering a save keeps, wherever the
    /// configuration agrees with it.
    public enum LayoutSource: Sendable {
        /// The file the save replaces, so an edit keeps what the user wrote.
        case fileBeingReplaced
        /// Other text, such as an imported file that replaces the current one wholesale.
        case text(String)
    }

    /// Save configuration to file with backup, and adopt it as the engine's current state.
    public func save(config: YAMLConfig, createBackup: Bool = true) throws {
        currentConfig = config
        originalContent = try Self.save(config, to: configPath, createBackup: createBackup, backups: backups)
    }

    /// Validate, serialize and write a configuration to `url`, returning the text written.
    ///
    /// Two of the three steps are pure and the third is one call. The engine is not needed to
    /// perform any of them — it was needed only to hold the destination, which every caller
    /// already had in hand.
    ///
    /// The file is written as an edit of `layoutSource` — by default the file it replaces — so
    /// the user's comments, blank lines and ordering survive wherever the configuration agrees.
    ///
    /// With `createBackup`, the file's current contents go into `backups` first — never beside
    /// the file, where each save used to leave an untracked `.backup` in the user's project — and
    /// only after the write succeeds are old backups pruned, so a failed write costs no history.
    /// A failed backup aborts the save. `now` gives the time the backup is stamped with.
    @discardableResult
    public static func save(
        _ config: YAMLConfig,
        to url: URL,
        createBackup: Bool = true,
        keepingLayoutOf layoutSource: LayoutSource = .fileBeingReplaced,
        backups: ConfigBackupStore = .standard,
        now: DateProvider = .system
    ) throws -> String {
        try validated(config)
        let yamlContent = try textToSave(config, to: url, keepingLayoutOf: layoutSource)
        if createBackup {
            try backups.backUp(url, at: now())
        }
        try SafeFileWriter.write(yamlContent, to: url, createBackup: false)
        if createBackup {
            backups.applyRetention(to: url)
        }
        return yamlContent
    }
}
