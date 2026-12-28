import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The Template Library: what applying one of its templates does.
extension RuleStudioWorld {
    /// `When the user applies the … template`. The user picks it, clicks Apply This Template… and saves the preview. A
    /// preview that shows something other than what is saved fails the step.
    func applyTemplate(named name: String) throws {
        let manager = ConfigurationTemplateManager(
            templatesDirectory: files.project.appendingPathComponent("../Templates"),
            backups: backups,
            now: .fixed(now)
        )
        guard let template = manager.allTemplates.first(where: { $0.name == name }) else {
            let names = manager.allTemplates.map(\.name).joined(separator: ", ")
            throw StepFailure("The Template Library has no \"\(name)\". It has \(names).")
        }
        try change {
            let preview = try manager.diff(applying: template, to: files.config)
            try manager.applyTemplate(template, to: files.config)
            try readBack()
            let saved = try YAMLConfigurationEngine.serialize(requireConfig())
            guard saved == preview.after else {
                throw StepFailure("The preview showed:\n\(preview.after)\nThe app saved:\n\(saved)")
            }
        }
    }
}
