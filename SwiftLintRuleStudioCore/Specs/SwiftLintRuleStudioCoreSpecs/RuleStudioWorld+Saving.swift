import Gherkin
import SwiftLintRuleStudioCore

/// Saving a rule's severity and options, as Rule Detail and the Rule Browser do.
extension RuleStudioWorld {
    /// Changes the settings `rule` has, in the file or in one it pulls in, and saves the file. A change that leaves
    /// them as they are fails the step, since the app would have nothing to save. `parameters` are the options
    /// SwiftLint prints.
    func changeSettings(
        of rule: String,
        parameters: [RuleParameter]? = nil,
        _ body: (inout RuleConfiguration) throws -> Void
    ) throws {
        var changed = try requireConfigKnowingLinkedRules()
        var settings = changed.settingsInEffect(of: rule) ?? RuleConfiguration(enabled: true)
        try body(&settings)
        try change {
            let written = changed.settings(of: rule)
            try changed.changeSettings(of: rule, to: settings, parameters: parameters)
            guard changed.settings(of: rule) != written else {
                throw StepFailure("The file has these settings for \(rule) already, so there is nothing to save.")
            }
            try save(changed)
        }
    }

    /// `When the user sets the severity of …`, for one rule or several together. The rules that are off are left out.
    func setSeverity(_ severity: Severity, of rules: [SwiftLintRuleStudioCore.Rule]) throws {
        let current = try requireConfigKnowingLinkedRules()
        var changed = current
        let skipped = changed.setSeverity(severity, of: rules)
        let thatAreOn = rules.filter { rule in !skipped.contains { $0.id == rule.id } }
        guard !skipped.isEmpty || !changed.overruledByLinkedConfigs(rules, severity: severity).isEmpty
            || rules.contains(where: { changed.settings(of: $0.id) != current.settings(of: $0.id) })
        else {
            let names = rules.map(\.id).joined(separator: ", ")
            throw StepFailure("The file has these settings for \(names) already, so there is nothing to save.")
        }
        if skipped.count < rules.count {
            try change {
                try changed.checkLinkedSettings(allow: severity, of: thatAreOn)
                try save(changed)
            }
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
