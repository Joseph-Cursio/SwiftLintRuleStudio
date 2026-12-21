//
//  MigrationAssistant.swift
//  SwiftLintRuleStudio
//
//  Service for migrating SwiftLint configs between versions
//

// MARK: - Types

public enum MigrationStep: Sendable, Identifiable, Equatable {
    case renameRule(from: String, newName: String)
    case removeDeprecatedRule(ruleId: String, reason: String)
    case updateParameter(ruleId: String, oldParam: String, newParam: String)
    case manualAction(description: String)

    public var id: String {
        switch self {
        case let .renameRule(from, newName): return "rename-\(from)-\(newName)"
        case .removeDeprecatedRule(let ruleId, _): return "remove-\(ruleId)"
        case let .updateParameter(ruleId, old, _): return "param-\(ruleId)-\(old)"
        case .manualAction(let desc): return "manual-\(desc.hashValue)"
        }
    }

    public var description: String {
        switch self {
        case let .renameRule(from, newName):
            return "Rename '\(from)' to '\(newName)'"

        case let .removeDeprecatedRule(ruleId, reason):
            return "Remove '\(ruleId)': \(reason)"

        case let .updateParameter(ruleId, oldParam, newParam):
            return "Update parameter on '\(ruleId)': '\(oldParam)' -> '\(newParam)'"

        case .manualAction(let desc):
            return desc
        }
    }

    public var canAutoApply: Bool {
        switch self {
        case .renameRule, .removeDeprecatedRule, .updateParameter: return true
        case .manualAction: return false
        }
    }

    public var iconName: String {
        switch self {
        case .renameRule: return "arrow.right"
        case .removeDeprecatedRule: return "trash"
        case .updateParameter: return "slider.horizontal.3"
        case .manualAction: return "exclamationmark.circle"
        }
    }
}

public struct MigrationPlan: Sendable, Equatable {
    public let fromVersion: String
    public let toVersion: String
    public let steps: [MigrationStep]

    public var totalSteps: Int { steps.count }
    public var canAutoApply: Bool { steps.allSatisfy(\.canAutoApply) }
    public var autoApplyableSteps: [MigrationStep] { steps.filter(\.canAutoApply) }
    public var manualSteps: [MigrationStep] { steps.filter { !$0.canAutoApply } }

    public init(
        fromVersion: String,
        toVersion: String,
        steps: [MigrationStep]
    ) {
        self.fromVersion = fromVersion
        self.toVersion = toVersion
        self.steps = steps
    }
}

// MARK: - Protocol

public protocol MigrationAssistantProtocol: Sendable {
    func detectMigrations(
        config: YAMLConfigurationEngine.YAMLConfig,
        fromVersion: String,
        toVersion: String
    ) -> MigrationPlan

    func applyMigration(
        _ plan: MigrationPlan,
        to config: inout YAMLConfigurationEngine.YAMLConfig
    )
}

// MARK: - Implementation

public final class MigrationAssistant: MigrationAssistantProtocol {

    public init() {
        // Declared only to make the initializer public.
    }

    public func detectMigrations(
        config: YAMLConfigurationEngine.YAMLConfig,
        fromVersion: String,
        toVersion: String
    ) -> MigrationPlan {
        var steps: [MigrationStep] = []

        // `ruleIdsAsWritten`, not `ruleIds`: a rule key with a severity shorthand
        // (`redundant_self_in_closure: error`) is held only as a passthrough node.
        let allRuleIds = config.ruleIdsAsWritten
        let builtInIds = config.builtInRuleIdsAsWritten

        // What the file has to change depends on the target version alone, as in Version Check, however
        // long ago SwiftLint made the change. A rename is offered only once the target version has the
        // new name: `variable_name` → `identifier_name` arrived in 0.17.0, so a 0.10 → 0.16 migration
        // that renamed it would leave a rule 0.16 does not know.
        for ruleId in builtInIds.sorted() {
            guard let newId = SwiftLintDeprecations.newName(of: ruleId, by: toVersion) else { continue }
            steps.append(.renameRule(from: ruleId, newName: newId))
        }

        let renamed = Set(steps.compactMap { step -> String? in
            guard case .renameRule(let from, _) = step else { return nil }
            return from
        })
        steps += removalSteps(for: builtInIds.subtracting(renamed), in: config, toVersion: toVersion)
        steps += deprecationSteps(for: builtInIds, in: config, toVersion: toVersion)

        // Check for new rules available (informational). A rule the target version has retired
        // is not available: `anyobject_protocol` arrived in 0.27.0, was deprecated in 0.50.0 and
        // removed in 0.57.0. Nor is one the config already uses, under its own name or an alias.
        let inUse = SwiftLintDeprecations.rulesInUse(allRuleIds)
        let newRules = SwiftLintDeprecations.rulesAdded(from: fromVersion, to: toVersion)
            .filter { !SwiftLintDeprecations.isRetired($0, by: toVersion) && !inUse.contains($0) }
        if !newRules.isEmpty {
            steps.append(.manualAction(
                description: "New rules available: \(newRules.joined(separator: ", ")). Consider enabling them."
            ))
        }

        return MigrationPlan(
            fromVersion: fromVersion,
            toVersion: toVersion,
            steps: steps
        )
    }

    public func applyMigration(
        _ plan: MigrationPlan,
        to config: inout YAMLConfigurationEngine.YAMLConfig
    ) {
        for step in plan.autoApplyableSteps {
            applyStep(step, to: &config)
        }
    }

    // MARK: - Private

    /// The steps for the rules among `ruleIds` that `toVersion` no longer has.
    ///
    /// When those are all `only_rules` lists, the list's rules get one manual step instead. An empty
    /// `only_rules` is SwiftLint's default mode, so removing them would turn on every default rule in a
    /// file that runs none; only the user can say which rules it should run.
    private func removalSteps(
        for ruleIds: Set<String>,
        in config: YAMLConfigurationEngine.YAMLConfig,
        toVersion: String
    ) -> [MigrationStep] {
        let removed = ruleIds.sorted().filter { SwiftLintDeprecations.isRemoved($0, by: toVersion) }
        let kept = wouldEmptyOnlyRules(removing: removed, from: config) ? Set(config.onlyRules ?? []) : []

        var steps = removed.filter { !kept.contains($0) }.map { ruleId in
            MigrationStep.removeDeprecatedRule(
                ruleId: ruleId,
                reason: SwiftLintDeprecations.removedRules[ruleId]?.message ?? ""
            )
        }
        if !kept.isEmpty {
            steps.append(.manualAction(
                description: "only_rules lists only rules SwiftLint has removed: "
                    + "\(kept.sorted().joined(separator: ", ")). Add the rules you want to run, then detect "
                    + "migrations again. Emptying the list would turn on SwiftLint's default rules."
            ))
        }
        return steps
    }

    /// A manual step for each of `ruleIds` that `toVersion` deprecates with no replacement: the rule still
    /// runs, so whether to drop it already is the user's choice.
    ///
    /// When `only_rules` lists only such rules and removed ones, dropping them all would empty it, so the
    /// step for a rule in the list says to add others first.
    private func deprecationSteps(
        for ruleIds: Set<String>,
        in config: YAMLConfigurationEngine.YAMLConfig,
        toVersion: String
    ) -> [MigrationStep] {
        let retired = ruleIds.filter { SwiftLintDeprecations.isRetired($0, by: toVersion) }
        let lastOnlyRules = wouldEmptyOnlyRules(removing: Array(retired), from: config) ? config.onlyRules ?? [] : []

        return ruleIds.sorted().compactMap { ruleId in
            SwiftLintDeprecations.deprecationWithoutReplacement(of: ruleId, by: toVersion).map { deprecation in
                var text = "Consider removing '\(ruleId)': \(deprecation.message)"
                if lastOnlyRules.contains(ruleId) {
                    text += " Add other rules to only_rules first: emptying the list would turn on SwiftLint's "
                        + "default rules."
                }
                return .manualAction(description: text)
            }
        }
    }

    private func wouldEmptyOnlyRules(
        removing ruleIds: [String],
        from config: YAMLConfigurationEngine.YAMLConfig
    ) -> Bool {
        // A custom rule keeps its place in the list, whatever rule SwiftLint once had by its name.
        let removed = Set(ruleIds).subtracting(config.customRuleIdsInReach)
        return config.usesOnlyRules && (config.onlyRules ?? []).allSatisfy(removed.contains)
    }

    private func applyStep(_ step: MigrationStep, to config: inout YAMLConfigurationEngine.YAMLConfig) {
        switch step {
        case let .renameRule(from, newName):
            config.renameRule(from, to: newName)

        case .removeDeprecatedRule(let ruleId, _):
            // The plan has no such step, unless the file has changed since it was made.
            guard !wouldEmptyOnlyRules(removing: [ruleId], from: config) else { return }
            config.rules.removeValue(forKey: ruleId)
            // A key the engine does not model (`inert_defer: error`) is held as a passthrough node.
            config.passthroughNodes.removeValue(forKey: ruleId)
            // In a list, the name of a custom rule is that rule.
            guard !config.customRuleIdsInReach.contains(ruleId) else { return }
            removeFromList(&config.disabledRules, item: ruleId)
            removeFromList(&config.optInRules, item: ruleId)
            removeFromList(&config.analyzerRules, item: ruleId)
            removeFromList(&config.onlyRules, item: ruleId)

        case let .updateParameter(ruleId, oldParam, newParam):
            if var params = config.rules[ruleId]?.parameters {
                if let value = params[oldParam] {
                    params.removeValue(forKey: oldParam)
                    params[newParam] = value
                    config.rules[ruleId]?.parameters = params
                }
            }

        case .manualAction:
            break // Manual actions are not auto-applied
        }
    }

    private func removeFromList(_ list: inout [String]?, item: String) {
        guard var items = list else { return }
        items.removeAll { $0 == item }
        list = items.isEmpty ? nil : items
    }
}
