//
//  VersionCompatibilityChecker.swift
//  SwiftLintRuleStudio
//
//  Service to check config compatibility with the installed SwiftLint version
//

// MARK: - Report Types

nonisolated public struct DeprecatedRuleInfo: Sendable, Identifiable, Equatable {
    public let id: String
    public let ruleId: String
    public let deprecatedInVersion: String
    public let replacement: String?
    public let message: String

    public init(
        id: String,
        ruleId: String,
        deprecatedInVersion: String,
        replacement: String?,
        message: String
    ) {
        self.id = id
        self.ruleId = ruleId
        self.deprecatedInVersion = deprecatedInVersion
        self.replacement = replacement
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

    public init(
        id: String,
        oldRuleId: String,
        newRuleId: String
    ) {
        self.id = id
        self.oldRuleId = oldRuleId
        self.newRuleId = newRuleId
    }
}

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
        var results: [DeprecatedRuleInfo] = []
        for ruleId in ruleIds.sorted() {
            if let entry = SwiftLintDeprecations.deprecatedRules[ruleId] {
                // Only report if current version is >= deprecated version
                if !SwiftLintDeprecations.isVersion(version, lessThan: entry.deprecatedInVersion) {
                    // Skip if also removed (will appear in removed list)
                    if let removedEntry = SwiftLintDeprecations.removedRules[ruleId] {
                        if !SwiftLintDeprecations.isVersion(version, lessThan: removedEntry.removedInVersion) {
                            continue // Will appear in removed rules
                        }
                    }
                    results.append(DeprecatedRuleInfo(
                        id: ruleId,
                        ruleId: ruleId,
                        deprecatedInVersion: entry.deprecatedInVersion,
                        replacement: entry.replacement,
                        message: entry.message
                    ))
                }
            }
        }
        return results
    }

    private func findRemovedRules(in ruleIds: Set<String>, version: String) -> [RemovedRuleInfo] {
        var results: [RemovedRuleInfo] = []
        for ruleId in ruleIds.sorted() {
            if let entry = SwiftLintDeprecations.removedRules[ruleId] {
                if !SwiftLintDeprecations.isVersion(version, lessThan: entry.removedInVersion) {
                    results.append(RemovedRuleInfo(
                        id: ruleId,
                        ruleId: ruleId,
                        removedInVersion: entry.removedInVersion,
                        replacement: entry.replacement,
                        message: entry.message
                    ))
                }
            }
        }
        return results
    }

    private func findRenamedRules(in ruleIds: Set<String>, version: String) -> [RenamedRuleInfo] {
        var results: [RenamedRuleInfo] = []
        for ruleId in ruleIds.sorted() {
            if let newId = SwiftLintDeprecations.renamedRules[ruleId], newId != ruleId {
                // A rename is an issue only once the installed version has the new name:
                // `identifier_name` replaced `variable_name` in 0.17.0, so a config for 0.16 that
                // still says `variable_name` is current, not renamed. The deprecation table carries
                // the version each rule was renamed in.
                if let renamedIn = SwiftLintDeprecations.deprecatedRules[ruleId]?.deprecatedInVersion,
                   SwiftLintDeprecations.isVersion(version, lessThan: renamedIn) {
                    continue
                }
                results.append(RenamedRuleInfo(
                    id: ruleId,
                    oldRuleId: ruleId,
                    newRuleId: newId
                ))
            }
        }
        return results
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
