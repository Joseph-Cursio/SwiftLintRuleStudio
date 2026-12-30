//
//  ConfigImportService.swift
//  SwiftLintRuleStudio
//
//  Service for importing SwiftLint configurations from URLs
//

import Foundation

// MARK: - Types

public enum ImportMode: Sendable {
    case replace
    case merge
}

public struct ConfigImportPreview: Sendable {
    public let sourceURL: URL
    public let fetchedYAML: String
    public let parsedConfig: YAMLConfigurationEngine.YAMLConfig
    /// What each mode would change in the project's file. A mode isn't here when there is no file
    /// to compare with, or when applying the import that way is refused.
    public let diffs: [ImportMode: YAMLConfigurationEngine.ConfigDiff]
    public let validationErrors: [String]

    public init(
        sourceURL: URL,
        fetchedYAML: String,
        parsedConfig: YAMLConfigurationEngine.YAMLConfig,
        validationErrors: [String],
        diffs: [ImportMode: YAMLConfigurationEngine.ConfigDiff] = [:]
    ) {
        self.sourceURL = sourceURL
        self.fetchedYAML = fetchedYAML
        self.parsedConfig = parsedConfig
        self.diffs = diffs
        self.validationErrors = validationErrors
    }
}

// MARK: - Protocol

public protocol ConfigImportServiceProtocol: Sendable {
    func fetchAndPreview(from url: URL, currentConfigPath: URL?) async throws -> ConfigImportPreview
    func applyImport(preview: ConfigImportPreview, mode: ImportMode, to configPath: URL) throws
}

// MARK: - Implementation

public final class ConfigImportService: ConfigImportServiceProtocol, Sendable {
    private let fetcher: URLConfigFetcherProtocol

    public init(fetcher: URLConfigFetcherProtocol? = nil) {
        self.fetcher = fetcher ?? URLConfigFetcher()
    }

    public func fetchAndPreview(from url: URL, currentConfigPath: URL?) async throws -> ConfigImportPreview {
        let yamlContent = try await fetcher.fetchConfig(from: url)

        // Parse the fetched YAML. This used to create a temporary directory, write
        // `yamlContent` into it, and construct an engine to read the file back — a round trip
        // through the filesystem to reach `parse(_:)`, which takes the string directly.
        var parsedConfig: YAMLConfigurationEngine.YAMLConfig
        var validationErrors: [String] = []

        do {
            parsedConfig = try YAMLConfigurationEngine.parse(yamlContent)
        } catch {
            // YAML that isn't a configuration: return empty config with validation warning
            parsedConfig = YAMLConfigurationEngine.YAMLConfig()
            validationErrors.append("Configuration appears empty - no rules defined.")
        }

        // Compare with the current config if it exists
        var diffs: [ImportMode: YAMLConfigurationEngine.ConfigDiff] = [:]
        var optionsLeftOut: [String] = []
        var mergeNeedsRepair = false

        if let currentPath = currentConfigPath,
           FileManager.default.fileExists(atPath: currentPath.path) {
            let current = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: currentPath)
            diffs = Self.diffs(from: current, importing: parsedConfig, writtenAs: yamlContent, at: currentPath)
            mergeNeedsRepair = current.hasOnlyRulesConflict
            // With no file to merge into, the whole import becomes the file.
            optionsLeftOut = current.optionsLeftOut(of: parsedConfig)
        }

        // Basic validation (only if no errors already added)
        if validationErrors.isEmpty, parsedConfig.namesNoRules {
            validationErrors.append("Configuration appears empty - no rules defined.")
        }
        let invalidRules = parsedConfig.rulesWithInvalidSettings.sorted()
        if !invalidRules.isEmpty {
            validationErrors.append(Self.invalidSettingsWarning(for: invalidRules))
        }
        if !optionsLeftOut.isEmpty {
            validationErrors.append(Self.optionsLeftOutWarning(for: optionsLeftOut))
        }
        if parsedConfig.hasOnlyRulesConflict {
            validationErrors.append(Self.onlyRulesConflictWarning)
        } else if mergeNeedsRepair {
            validationErrors.append(Self.mergeNeedsRepairWarning)
        }

        return ConfigImportPreview(
            sourceURL: url,
            fetchedYAML: yamlContent,
            parsedConfig: parsedConfig,
            validationErrors: validationErrors,
            diffs: diffs
        )
    }

    /// What `applyImport` would change in `current`, the file at `path`, for each mode it wouldn't refuse. Each
    /// result can pull in other configs than `current` does.
    private static func diffs(
        from current: YAMLConfigurationEngine.YAMLConfig,
        importing imported: YAMLConfigurationEngine.YAMLConfig,
        writtenAs text: String,
        at path: URL
    ) -> [ImportMode: YAMLConfigurationEngine.ConfigDiff] {
        guard !imported.hasOnlyRulesConflict else { return [:] }
        let replacement = ConfigTreeDiscovery.knowingLinkedRules(imported, at: path)
        var diffs: [ImportMode: YAMLConfigurationEngine.ConfigDiff] = [:]
        diffs[.replace] = YAMLConfigurationEngine.diff(
            from: current, to: replacement, savedTo: path, keepingLayoutOf: .text(text)
        )
        if !current.hasOnlyRulesConflict {
            let merged = merge(existing: current, imported: imported, at: path)
            diffs[.merge] = YAMLConfigurationEngine.diff(from: current, to: merged, savedTo: path)
        }
        return diffs
    }

    /// Shown for an import SwiftLint itself would reject (issue #83); applying it is refused.
    static let onlyRulesConflictWarning = "SwiftLint rejects this configuration: it lists rules under "
        + "only_rules and also under opt_in_rules or disabled_rules, so it can't be imported."

    /// Shown when SwiftLint rejects the project's own file, which a merge would build on.
    static let mergeNeedsRepairWarning = "Merge can't be used until your .swiftlint.yml is repaired: it lists "
        + "rules under only_rules and also under opt_in_rules or disabled_rules, which SwiftLint rejects."

    /// Shown for rules whose lines in the import do nothing, such as `force_cast: false`.
    private static func invalidSettingsWarning(for rules: [String]) -> String {
        "SwiftLint can't read the settings of \(rules.joined(separator: ", ")), so importing them changes "
            + "nothing. To turn a rule off, list it under disabled_rules."
    }

    /// Shown for the import's options that a merge doesn't take.
    private static func optionsLeftOutWarning(for options: [String]) -> String {
        "Merge leaves out \(options.joined(separator: ", ")), because a file that an option names "
            + "isn't imported with it."
    }

    public func applyImport(preview: ConfigImportPreview, mode: ImportMode, to configPath: URL) throws {
        // Refused in both modes. Replace would write it as is, and Merge would quietly drop
        // half of it when the import's `only_rules` takes over.
        if preview.parsedConfig.hasOnlyRulesConflict {
            throw YAMLConfigError.onlyRulesConflict
        }
        switch mode {
        case .replace:
            // The imported file replaces this one, so it's the imported file's comments and
            // layout that should survive, not those of the file being replaced.
            try YAMLConfigurationEngine.save(
                preview.parsedConfig,
                to: configPath,
                keepingLayoutOf: .text(preview.fetchedYAML)
            )

        case .merge:
            // Load existing config and merge, or save the import as-is if none exists.
            if FileManager.default.fileExists(atPath: configPath.path) {
                let existing = try YAMLConfigurationEngine.loadConfig(at: configPath)
                // An existing file SwiftLint rejects is repaired through the app's previewed
                // fix, not here: an import with `only_rules` would clear its lists and save a
                // repair nobody reviewed.
                if existing.hasOnlyRulesConflict {
                    throw YAMLConfigError.onlyRulesConflict
                }
                let merged = Self.merge(existing: existing, imported: preview.parsedConfig, at: configPath)
                try YAMLConfigurationEngine.save(merged, to: configPath)
            } else {
                try YAMLConfigurationEngine.save(
                    preview.parsedConfig, to: configPath, createBackup: false
                )
            }
        }
    }

    /// Merge `imported` onto `existing`: imported rule configs override conflicts, matching a
    /// rule's deprecated name with its current one, every list field unions, custom rules join
    /// the file's own, and `reporter` and SwiftLint's other options are overridden when the
    /// import provides them. Options that name a file stay behind
    /// (``YAMLConfigurationEngine/YAMLConfig/optionsLeftOut(of:)``).
    ///
    /// The rule lists combine the way SwiftLint combines a parent config with a child
    /// config, the import playing the child, so two files SwiftLint accepts merge into one it
    /// accepts. A plain union of every list used to put one file's `only_rules` beside the
    /// other's `opt_in_rules` or `disabled_rules` — the combination SwiftLint rejects
    /// (issue #83).
    ///
    /// - An import with `only_rules` replaces the existing `opt_in_rules` and
    ///   `disabled_rules`; its allowlist joins any the existing file already has.
    /// - An import without one folds into an existing `only_rules`: its opt-in rules join the
    ///   allowlist and its disabled rules leave it. This differs from a child config in two ways,
    ///   since the result is one file. If the import disables `custom_rules`, every custom rule
    ///   leaves the allowlist, where SwiftLint would keep those it had on. And the allowlist is
    ///   never emptied: see ``YAMLConfigurationEngine/YAMLConfig/normalizedRuleLists()``.
    /// - Two files without `only_rules` union every list, as before.
    ///
    /// `applyImport` refuses to merge into an existing file SwiftLint already rejects.
    ///
    /// The result knows the configs it pulls in from `path`, where it goes, whose custom rules `custom_rules` in
    /// `only_rules` can stand for.
    static func merge(
        existing: YAMLConfigurationEngine.YAMLConfig,
        imported: YAMLConfigurationEngine.YAMLConfig,
        at path: URL
    ) -> YAMLConfigurationEngine.YAMLConfig {
        var merged = existing
        merged.takeSettings(from: imported)
        merged.excluded = unioned(merged.excluded, imported.excluded)
        merged.analyzerRules = unioned(merged.analyzerRules, imported.analyzerRules)
        merged.included = unioned(merged.included, imported.included)
        if let reporter = imported.reporter {
            merged.reporter = reporter
        }

        if imported.usesOnlyRules {
            merged.onlyRules = unioned(existing.usesOnlyRules ? existing.onlyRules : nil, imported.onlyRules)
            merged.optInRules = nil
            merged.disabledRules = nil
        } else {
            merged.disabledRules = unioned(merged.disabledRules, imported.disabledRules)
            merged.optInRules = unioned(merged.optInRules, imported.optInRules)
            merged.onlyRules = unioned(merged.onlyRules, imported.onlyRules)
        }
        merged.takeCustomRules(from: imported)
        merged.takeOptions(from: imported)
        return ConfigTreeDiscovery.knowingLinkedRules(merged, at: path).normalizedRuleLists()
    }

    /// The sorted union of two optional string lists, or `existing` unchanged when
    /// `imported` is nil.
    private static func unioned(_ existing: [String]?, _ imported: [String]?) -> [String]? {
        guard let imported else { return existing }
        return Array(Set(existing ?? []).union(imported)).sorted()
    }
}
