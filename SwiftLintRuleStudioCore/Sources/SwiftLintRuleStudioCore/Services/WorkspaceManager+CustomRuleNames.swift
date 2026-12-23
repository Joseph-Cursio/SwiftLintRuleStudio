//
//  WorkspaceManager+CustomRuleNames.swift
//  SwiftLintRuleStudio
//
//  The warning about custom rules with the names of SwiftLint's own, and the user's dismissals of it.
//

import Foundation

public extension WorkspaceManager {
    /// The current workspace's custom rules with the name of one of `rules`, SwiftLint's own, except those the user
    /// has dismissed the warning about. Refreshed by `checkConfigRuleLists()`.
    func customRuleConflicts(with rules: [Rule]) -> [CustomRuleConflict] {
        guard let currentWorkspace, !configCustomRuleIds.isEmpty else { return [] }
        let dismissed = dismissedCustomRuleNames[currentWorkspace.id.uuidString] ?? []
        return CustomRuleConflictDetector().conflicts(
            customRuleIdentifiers: configCustomRuleIds.subtracting(dismissed),
            builtInRuleIdentifiers: Set(rules.map(\.id))
        )
    }

    /// Stops warning about `conflicts` in the current workspace, for good. Another name is warned about still.
    func dismiss(_ conflicts: [CustomRuleConflict]) {
        guard let currentWorkspace else { return }
        let names = Set(dismissedCustomRuleNames[currentWorkspace.id.uuidString] ?? [])
            .union(conflicts.map(\.ruleIdentifier))
        dismissedCustomRuleNames[currentWorkspace.id.uuidString] = names.sorted()
        userDefaults.set(dismissedCustomRuleNames, forKey: Self.dismissedCustomRuleNamesKey)
    }
}

extension WorkspaceManager {
    /// UserDefaults key for the names the user dismissed the warning about, by the workspace's id
    static let dismissedCustomRuleNamesKey = "SwiftLintRuleStudio.dismissedCustomRuleNames"

    func loadDismissedCustomRuleNames() {
        dismissedCustomRuleNames = userDefaults.dictionary(forKey: Self.dismissedCustomRuleNamesKey)
            as? [String: [String]] ?? [:]
    }
}
