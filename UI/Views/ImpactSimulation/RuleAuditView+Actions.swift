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

    /// What came of enabling rules.
    struct EnableOutcome {
        let enabled: Set<String>
        /// Why the others stay off, or nil when there are none.
        let refusal: (any Error)?
    }

    /// Turns `ruleIds` on in the configuration at `configPath`, routing each by
    /// its classification in `rules`, backing the file up first, and announcing
    /// the change so the rest of the app re-reads the configuration.
    ///
    /// A rule that a `child_config` turns off can't be turned on in this file, so
    /// it is left out, and the outcome says why.
    @discardableResult
    static func enableRules(
        _ ruleIds: Set<String>,
        configPath: URL,
        rules: [Rule]
    ) throws -> EnableOutcome {
        var config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)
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
            try YAMLConfigurationEngine.save(config, to: configPath)
            postRuleChangeNotification(ruleIds: Array(enabled))
        }
        return EnableOutcome(enabled: enabled, refusal: refusal)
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
        model.isEnabling = false
        model.errorMessage = nil
        model.showError = false
    }

    func selectAndEnableAllSafeRules() {
        model.selectedRules = Set(RuleAuditView.safeDisabledRuleIds(in: model.auditEntries))
        enableSelectedRules()
    }

    func enableSingleRule(_ rule: Rule) {
        model.selectedRules = [rule.id]
        enableSelectedRules()
    }

    func enableSelectedRules() {
        guard let configPath = RuleAuditView.enableConfigPath(
            for: dependencies.workspaceManager.currentWorkspace
        ) else {
            return
        }

        model.isEnabling = true
        let ruleIds = model.selectedRules
        let knownRules = dependencies.ruleRegistry.rules

        Task {
            do {
                let outcome = try RuleAuditView.enableRules(ruleIds, configPath: configPath, rules: knownRules)

                // Update entries to reflect newly enabled rules
                model.auditEntries = RuleAuditView.markEntriesEnabled(
                    in: model.auditEntries,
                    ruleIds: outcome.enabled
                )
                if let refusal = outcome.refusal {
                    model.errorMessage = refusal.localizedDescription
                    model.showError = true
                }

                model.selectedRules.removeAll()
                model.isEnabling = false
            } catch {
                model.errorMessage = error.localizedDescription
                model.showError = true
                model.isEnabling = false
            }
        }
    }
}
