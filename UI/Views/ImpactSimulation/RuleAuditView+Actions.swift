//
//  RuleAuditView+Actions.swift
//  SwiftLintRuleStudio
//
//  Enabling rules from the audit: selection, configuration writes, and the
//  view state that goes with them. Running the audit lives in +Audit.
//

import Foundation
import SwiftLintRuleStudioCore

// MARK: - Enabling Rules

extension RuleAuditView {
    /// The ids of entries that are currently disabled and were measured with no
    /// violations, i.e. the rules that can be turned on without creating work. A
    /// failed or unmeasurable simulation is never `.safe`: its impact is unknown.
    static func safeDisabledRuleIds(in entries: [RuleAuditEntry]) -> [String] {
        entries
            .filter { !$0.isCurrentlyEnabled && $0.effortCategory == .safe }
            .map(\.id)
    }

    /// The configuration file an enable action would write to: nil when there is
    /// no current workspace, or the workspace has no configuration file, in
    /// which case there is nothing to enable a rule in.
    static func enableConfigPath(for workspace: Workspace?) -> URL? {
        workspace?.configPath
    }

    /// The configuration with rules turned on, not saved yet.
    struct EnablePlan {
        let current: YAMLConfigurationEngine.YAMLConfig
        let proposed: YAMLConfigurationEngine.YAMLConfig
        let outcome: EnableOutcome
    }

    /// What came of enabling rules.
    struct EnableOutcome {
        let enabled: Set<String>
        /// Why the others stay off, or nil when there are none.
        let refusal: (any Error)?
    }

    /// Turns `ruleIds` on in the configuration at `configPath`, routing each by
    /// its classification in `rules`. Nothing is written.
    ///
    /// A rule that a `child_config` turns off can't be turned on in this file, so
    /// it is left out, and the outcome says why.
    static func planEnabling(
        _ ruleIds: Set<String>,
        configPath: URL,
        rules: [Rule]
    ) throws -> EnablePlan {
        let current = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)
        var config = current
        let selected = rules.filter { ruleIds.contains($0.id) }
        let enabled = ruleIds.subtracting(config.overruledByLinkedConfigs(selected, enabled: true).map(\.id))
        var refusal: (any Error)?
        do {
            try config.checkLinkedConfigs(allow: selected, enabled: true)
        } catch {
            refusal = error
        }

        if refusal == nil || !enabled.isEmpty {
            let classification = ruleClassification(from: rules)
            applyEnableRules(
                config: &config,
                ruleIds: enabled.sorted(),
                optInRuleIds: classification.optInRuleIds,
                analyzerRuleIds: classification.analyzerRuleIds
            )
        }
        return EnablePlan(
            current: current, proposed: config, outcome: EnableOutcome(enabled: enabled, refusal: refusal)
        )
    }

    /// Saves what ``planEnabling(_:configPath:rules:)`` makes of the configuration, backing the file up first, and
    /// announces the change so the rest of the app re-reads the configuration.
    @discardableResult
    static func enableRules(
        _ ruleIds: Set<String>,
        configPath: URL,
        rules: [Rule]
    ) throws -> EnableOutcome {
        let plan = try planEnabling(ruleIds, configPath: configPath, rules: rules)
        if plan.outcome.refusal == nil || !plan.outcome.enabled.isEmpty {
            try YAMLConfigurationEngine.save(plan.proposed, to: configPath)
            postRuleChangeNotification(ruleIds: Array(plan.outcome.enabled))
        }
        return plan.outcome
    }

    private static let alreadyOn = "Your .swiftlint.yml has this already, so there is nothing to save."

    /// What enabling `ruleIds` would write, to review first, with why any are left out. Throws when none can be
    /// turned on in this file. `onEnabled` gets those that were, once it is saved.
    static func prepareEnabling(
        _ ruleIds: Set<String>,
        configPath: URL,
        rules: [Rule],
        onEnabled: @escaping (Set<String>) -> Void
    ) throws -> PreparedConfigChange {
        let plan = try planEnabling(ruleIds, configPath: configPath, rules: rules)
        if let refusal = plan.outcome.refusal, plan.outcome.enabled.isEmpty { throw refusal }
        // SwiftLint rejects such a file, and saving it is refused. Better said before the preview than after.
        if plan.proposed.hasOnlyRulesConflict { throw YAMLConfigError.onlyRulesConflict }
        let diff = YAMLConfigurationEngine.diff(from: plan.current, to: plan.proposed, savedTo: configPath)
        let refusal = plan.outcome.refusal?.localizedDescription
        // Without a refusal it's about every rule, and with one about the rest.
        let unchanged = refusal == nil ? alreadyOn : "Your .swiftlint.yml has the other rules on already."
        let notes = [refusal, diff.before == diff.after ? unchanged : nil].compactMap(\.self)
        return PreparedConfigChange(
            diff: diff,
            note: notes.isEmpty ? nil : notes.joined(separator: "\n\n"),
            isNeeded: diff.before != diff.after,
            whenNotNeeded: { onEnabled(plan.outcome.enabled) },
            write: {
                let outcome = try enableRules(ruleIds, configPath: configPath, rules: rules)
                onEnabled(outcome.enabled)
            }
        )
    }

    /// Splits `rules` into the opt-in and analyzer id sets that both the enable
    /// path and the simulator need. Analyzer rules are kept out of the opt-in
    /// set so every rule is routed to exactly one list.
    static func ruleClassification(from rules: [Rule]) -> RuleClassification {
        RuleClassification(
            optInRuleIds: Set(rules.filter { $0.isOptIn && !$0.isAnalyzer }.map(\.id)),
            analyzerRuleIds: Set(rules.filter(\.isAnalyzer).map(\.id))
        )
    }

    static func applyEnableRules(
        config: inout YAMLConfigurationEngine.YAMLConfig,
        ruleIds: [String],
        optInRuleIds: Set<String>,
        analyzerRuleIds: Set<String> = []
    ) {
        for ruleId in ruleIds {
            // only_rules when the file has one, otherwise opt_in_rules / analyzer_rules.
            // This used to add an opt-in rule to opt_in_rules *and* only_rules, so "Enable
            // all safe rules" duplicated every safe opt-in rule into the combination
            // SwiftLint rejects (issue #83).
            config.turnOnRule(
                ruleId,
                kind: RuleListKind(
                    isOptIn: optInRuleIds.contains(ruleId),
                    isAnalyzer: analyzerRuleIds.contains(ruleId)
                )
            )
        }
    }

    /// Returns `entries` with every entry named in `ruleIds` flipped to enabled,
    /// preserving order and each entry's existing impact result.
    static func markEntriesEnabled(
        in entries: [RuleAuditEntry],
        ruleIds: Set<String>
    ) -> [RuleAuditEntry] {
        entries.map { entry in
            guard ruleIds.contains(entry.id) else { return entry }
            return RuleAuditEntry(
                rule: entry.rule,
                impactResult: entry.impactResult,
                isCurrentlyEnabled: true
            )
        }
    }

    static func postRuleChangeNotification(ruleIds: [String]) {
        NotificationCenter.default.post(
            name: .ruleConfigurationDidChange,
            object: nil,
            userInfo: ["ruleIds": ruleIds]
        )
    }
}

extension RuleAuditContent {
    func resetAuditState() {
        // Stops a running audit, whose results belong to the workspace that just closed —
        // even when the same folder was reopened, which keeps its workspace's identity.
        model.auditRunner.cancel()
        model.auditEntries = []
        model.selectedRules.removeAll()
        model.expandedRuleId = nil
        model.totalSwiftFiles = 0
        model.auditDuration = 0
        model.auditProgress = nil
        model.isAuditing = false
        model.preview.cancel()
        model.errorMessage = nil
        model.showError = false
    }

    func enableAllSafeRules() {
        previewEnabling(Set(RuleAuditView.safeDisabledRuleIds(in: model.auditEntries)))
    }

    /// The checked rules, whatever the audit found: the rows show their violations.
    func enableSelectedRules() {
        previewEnabling(model.selectedRules)
    }

    func enableSingleRule(_ rule: Rule) {
        previewEnabling([rule.id])
    }

    /// Shows what enabling the rules would change. The preview's own button saves it.
    private func previewEnabling(_ ruleIds: Set<String>) {
        guard let configPath = RuleAuditView.enableConfigPath(
            for: dependencies.workspaceManager.currentWorkspace
        ) else {
            return
        }
        let knownRules = dependencies.ruleRegistry.rules
        do {
            try model.preview.show { [model] in
                try RuleAuditView.prepareEnabling(
                    ruleIds, configPath: configPath, rules: knownRules, onEnabled: model.markEnabled
                )
            }
        } catch {
            show(error)
        }
    }

    func show(_ error: any Error) {
        model.errorMessage = error.localizedDescription
        model.showError = true
    }
}
