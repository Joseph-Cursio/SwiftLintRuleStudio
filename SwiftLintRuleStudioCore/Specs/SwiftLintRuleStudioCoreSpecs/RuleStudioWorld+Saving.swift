import Gherkin
import SwiftLintRuleStudioCore

/// Saving a rule's severity and options, as Rule Detail and the Rule Browser do.
extension RuleStudioWorld {
    /// Changes the settings the file has for `rule` and saves it. A change that leaves them as they are fails the step,
    /// since the app would have nothing to save.
    func changeSettings(of rule: String, _ body: (inout RuleConfiguration) throws -> Void) throws {
        var changed = try requireConfig()
        let current = changed.settings(of: rule)
        var settings = current ?? RuleConfiguration(enabled: true)
        try body(&settings)
        guard settings != current else {
            throw StepFailure("The file has these settings for \(rule) already, so there is nothing to save.")
        }
        try change {
            changed.setSettings(settings, of: rule)
            try save(changed)
        }
    }

    /// `When the user sets the severity of …`, for one rule or several together. The rules that are off are left out.
    func setSeverity(_ severity: Severity, of rules: [SwiftLintRuleStudioCore.Rule]) throws {
        let current = try requireConfig()
        var changed = current
        let skipped = changed.setSeverity(severity, of: rules)
        guard !skipped.isEmpty || rules.contains(where: { changed.settings(of: $0.id) != current.settings(of: $0.id) })
        else {
            let names = rules.map(\.id).joined(separator: ", ")
            throw StepFailure("The file has these settings for \(names) already, so there is nothing to save.")
        }
        if skipped.count < rules.count {
            try change { try save(changed) }
        }
        leftOut = skipped.map(\.id)
    }

    /// `Then the app leaves out these rules, since they are off:`. Asking lets the scenario go on.
    func takeLeftOut() throws -> [String] {
        guard !leftOut.isEmpty else {
            throw StepFailure("The app left out no rules.")
        }
        defer { leftOut = [] }
        return leftOut
    }
}
