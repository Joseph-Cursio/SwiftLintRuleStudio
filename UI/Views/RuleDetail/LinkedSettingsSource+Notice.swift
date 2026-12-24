//
//  LinkedSettingsSource+Notice.swift
//  SwiftLintRuleStudio
//

import SwiftLintRuleStudioCore

extension LinkedSettingsSource {
    /// What Rule Detail says where a rule's settings aren't those of the workspace's own file.
    var settingsNotice: String {
        switch self {
        case .parentConfig(let name):
            "The settings of this rule come from \(name), through parent_config. If you change one, a save writes "
                + "them all to .swiftlint.yml, and SwiftLint goes by those instead."

        case .childConfig(let name):
            "The settings of this rule come from \(name), through child_config. SwiftLint reads that file last, so "
                + "change them there."
        }
    }
}
