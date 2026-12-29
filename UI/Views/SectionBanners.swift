//
//  SectionBanners.swift
//  SwiftLintRuleStudio
//
//  The warnings above every section.
//

import SwiftLintRuleStudioCore
import SwiftUI

/// What is wrong with the violations database or the configuration, above the section that is open.
struct SectionBanners: View {
    let selection: AppSection?
    let storageProblem: ViolationStorageProblem?
    let workspaceManager: WorkspaceManager
    let ruleRegistry: RuleRegistry

    var body: some View {
        if let storageProblem {
            ViolationStorageProblemBanner(problem: storageProblem)
                .padding()
        }
        if workspaceManager.configFileMissing {
            ConfigRecommendationView(workspaceManager: workspaceManager)
                .padding()
        }
        if let problem = workspaceManager.configRuleListsProblem,
           let configPath = workspaceManager.currentWorkspace?.configPath {
            RuleListsProblemBanner(problem: problem, configPath: configPath)
                .padding()
                .id(configPath)
        }
        // The Config Map says so itself, beside the files.
        if selection != .configMap, let problem = workspaceManager.ignoredConfigProblem {
            IgnoredConfigurationBanner(problem: problem)
                .padding()
        }
        // The Config Map has its own warning, beside the file that defines the rule.
        if selection != .configMap, !customRuleConflicts.isEmpty {
            CustomRuleNameBanner(conflicts: customRuleConflicts) {
                workspaceManager.dismiss(customRuleConflicts)
            }
            .padding()
        }
    }

    private var customRuleConflicts: [CustomRuleConflict] {
        workspaceManager.customRuleConflicts(with: ruleRegistry.rules)
    }
}
