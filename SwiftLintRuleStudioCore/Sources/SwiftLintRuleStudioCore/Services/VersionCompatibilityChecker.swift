//
//  VersionCompatibilityChecker.swift
//  SwiftLintRuleStudio
//
//  Service to check config compatibility with the installed SwiftLint version
//

// MARK: - Report Types

/// A rule SwiftLint still runs but is giving up, with no rule to use instead. One it renamed is a
/// `RenamedRuleInfo`, though SwiftLint calls the old name deprecated too.
nonisolated public struct DeprecatedRuleInfo: Sendable, Identifiable, Equatable {
    public let id: String
    public let ruleId: String
    public let deprecatedInVersion: String
    public let message: String

    public init(
        id: String,
        ruleId: String,
        deprecatedInVersion: String,
        message: String
    ) {
        self.id = id
        self.ruleId = ruleId
        self.deprecatedInVersion = deprecatedInVersion
        self.message = message
    }
}

nonisolated public struct RemovedRuleInfo: Sendable, Identifiable, Equatable {
    public let id: String
    public let ruleId: String
    public let removedInVersion: String
    public let replacement: String?
    public let message: String

    public init(
        id: String,
        ruleId: String,
        removedInVersion: String,
        replacement: String?,
        message: String
    ) {
        self.id = id
        self.ruleId = ruleId
        self.removedInVersion = removedInVersion
        self.replacement = replacement
        self.message = message
    }
}

nonisolated public struct RenamedRuleInfo: Sendable, Identifiable, Equatable {
    public let id: String
    public let oldRuleId: String
    public let newRuleId: String
    /// What the rename means for the rule, such as an option that keeps the old behavior.
    public let message: String

    public init(
        id: String,
        oldRuleId: String,
        newRuleId: String,
        message: String
    ) {
        self.id = id
        self.oldRuleId = oldRuleId
        self.newRuleId = newRuleId
        self.message = message
    }
}

/// The rules of a configuration that the installed SwiftLint has renamed, deprecated or removed, each
/// in one list only, so `totalIssueCount` counts each once.
nonisolated public struct CompatibilityReport: Sendable, Equatable {
    public let swiftLintVersion: String
    public let deprecatedRules: [DeprecatedRuleInfo]
    public let removedRules: [RemovedRuleInfo]
    public let renamedRules: [RenamedRuleInfo]
    public let availableNewRules: [String]

    public var hasIssues: Bool {
        !deprecatedRules.isEmpty || !removedRules.isEmpty || !renamedRules.isEmpty
    }

    public var totalIssueCount: Int {
        deprecatedRules.count + removedRules.count + renamedRules.count
    }

    public init(
        swiftLintVersion: String,
        deprecatedRules: [DeprecatedRuleInfo],
        removedRules: [RemovedRuleInfo],
        renamedRules: [RenamedRuleInfo],
        availableNewRules: [String]
    ) {
        self.swiftLintVersion = swiftLintVersion
        self.deprecatedRules = deprecatedRules
        self.removedRules = removedRules
        self.renamedRules = renamedRules
        self.availableNewRules = availableNewRules
    }
}

// MARK: - Protocol

public protocol VersionCompatibilityCheckerProtocol: Sendable {
    func checkCompatibility(
        config: YAMLConfigurationEngine.YAMLConfig,
        swiftLintVersion: String
    ) -> CompatibilityReport
}

// MARK: - Implementation

public final class VersionCompatibilityChecker: VersionCompatibilityCheckerProtocol {

    public init() {
        // Declared only to make the initializer public.
    }

    public func checkCompatibility(
        config: YAMLConfigurationEngine.YAMLConfig,
        swiftLintVersion: String
    ) -> CompatibilityReport {
        // `ruleIdsAsWritten`, not `ruleIds`: a rule key with a severity shorthand
        // (`redundant_self_in_closure: error`) is held only as a passthrough node.
        let allConfigRuleIds = config.ruleIdsAsWritten
        let builtInIds = config.builtInRuleIdsAsWritten

        let deprecated = findDeprecatedRules(in: builtInIds, version: swiftLintVersion)
        let removed = findRemovedRules(in: builtInIds, version: swiftLintVersion)
        let renamed = findRenamedRules(in: builtInIds, version: swiftLintVersion)
        let newRules = findNewRulesAvailable(configRuleIds: allConfigRuleIds, version: swiftLintVersion)

        return CompatibilityReport(
            swiftLintVersion: swiftLintVersion,
            deprecatedRules: deprecated,
            removedRules: removed,
            renamedRules: renamed,
            availableNewRules: newRules
        )
    }

    // MARK: - Private

    private func findDeprecatedRules(in ruleIds: Set<String>, version: String) -> [DeprecatedRuleInfo] {
        ruleIds.sorted().compactMap { ruleId in
            SwiftLintDeprecations.deprecationWithoutReplacement(of: ruleId, by: version).map { entry in
                DeprecatedRuleInfo(
                    id: ruleId,
                    ruleId: ruleId,
                    deprecatedInVersion: entry.deprecatedInVersion,
                    message: entry.message
                )
            }
        }
    }

    private func findRemovedRules(in ruleIds: Set<String>, version: String) -> [RemovedRuleInfo] {
        ruleIds.sorted().compactMap { ruleId in
            guard SwiftLintDeprecations.isRemoved(ruleId, by: version),
                  let entry = SwiftLintDeprecations.removedRules[ruleId] else { return nil }
            return RemovedRuleInfo(
                id: ruleId,
                ruleId: ruleId,
                removedInVersion: entry.removedInVersion,
                replacement: entry.replacement,
                message: entry.message
            )
        }
    }

    private func findRenamedRules(in ruleIds: Set<String>, version: String) -> [RenamedRuleInfo] {
        ruleIds.sorted().compactMap { ruleId in
            SwiftLintDeprecations.newName(of: ruleId, by: version).map { newId in
                RenamedRuleInfo(
                    id: ruleId,
                    oldRuleId: ruleId,
                    newRuleId: newId,
                    message: SwiftLintDeprecations.deprecatedRules[ruleId]?.message ?? ""
                )
            }
        }
    }

    private func findNewRulesAvailable(configRuleIds: Set<String>, version: String) -> [String] {
        // Gather all rules added up to the current version that it still offers: a rule removed or
        // deprecated without a replacement by then (`anyobject_protocol` from 0.50.0) is not one to enable.
        var allAvailable: Set<String> = []
        for (ver, rules) in SwiftLintDeprecations.versionRuleAdditions
            where !SwiftLintDeprecations.isVersion(version, lessThan: ver) {
            allAvailable.formUnion(rules.filter { !SwiftLintDeprecations.isRetired($0, by: version) })
        }
        // Return rules the config does not already use, under their own name or an alias:
        // a config with `redundant_optional_initialization` already has `implicit_optional_initialization`.
        return allAvailable.subtracting(SwiftLintDeprecations.rulesInUse(configRuleIds)).sorted()
    }
}
