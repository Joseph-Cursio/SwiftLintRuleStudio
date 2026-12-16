import Gherkin
import SwiftLintRuleStudioCore

/// Saving a rule's severity and options, as Rule Detail and the Rule Browser do.
extension RuleStudioWorld {
    /// Changes the settings the file has for `rule` and saves it. A change that leaves them as they are fails the step,
    /// since the app would have nothing to save.
    func changeSettings(of rule: String, _ body: (inout RuleConfiguration) -> Void) throws {
        var changed = try requireConfig()
        let current = changed.settings(of: rule)
        var settings = current ?? RuleConfiguration(enabled: true)
        body(&settings)
        guard settings != current else {
            throw StepFailure("The file has these settings for \(rule) already, so there is nothing to save.")
        }
        try change {
            changed.setSettings(settings, of: rule)
            try save(changed)
        }
    }
}
