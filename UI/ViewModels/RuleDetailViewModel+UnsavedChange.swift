//
//  RuleDetailViewModel+UnsavedChange.swift
//  SwiftLintRuleStudio
//
//  A rule's edits, kept when its pane goes, and asked about when another workspace opens or the app quits
//

import Foundation
import SwiftLintRuleStudioCore

extension RuleDetailViewModel: UnsavedChangeHolder {
    var unsavedChange: String? {
        pendingChanges == nil ? nil : rule.name
    }

    func saveUnsavedChange() throws {
        try saveConfiguration()
    }

    func discardUnsavedChange() {
        cancelChanges()
    }
}

extension UnsavedChanges {
    /// The model for `rule`'s pane in `workspace`: the one that has the rule's edits or is on screen in another
    /// window, or else a new one. So a rule has one set of edits, wherever it is shown.
    func ruleDetail(of rule: Rule, in workspace: URL?) -> RuleDetailViewModel {
        holders.lazy.compactMap { $0 as? RuleDetailViewModel }
            .first { $0.rule.id == rule.id && $0.workspace == workspace }
            ?? RuleDetailViewModel(rule: rule, workspace: workspace)
    }

    /// Whether the rule has edits that aren't saved.
    func hasEdits(toRule identifier: String?) -> Bool {
        contains { ($0 as? RuleDetailViewModel)?.rule.id == identifier }
    }

    /// Has the edits that no pane shows follow a change to the configuration, as an open pane does itself. One
    /// that the file has by now isn't an edit any more.
    func reloadKeptRules() {
        keptHolders.lazy.compactMap { $0 as? RuleDetailViewModel }.forEach { try? $0.loadConfiguration() }
    }
}
