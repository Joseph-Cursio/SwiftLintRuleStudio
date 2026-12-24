import Gherkin
import SwiftLintRuleStudioCore

/// A rule's options, as Rule Detail's form offers them.
extension RuleStudioWorld {
    /// What the app knows of `rule`, read from what SwiftLint prints, or nil when no step says what that is. Its
    /// `parameters` are the options Rule Detail offers.
    func printedRule(named rule: String) async throws -> SwiftLintRuleStudioCore.Rule? {
        guard let printed = printedOptions[rule] else { return nil }
        let swiftLint = StandInSwiftLint(swiftFiles: [], rules: [])
        // As SwiftLint has it: the options are indented, and stand between the description and the examples.
        let options = printed.split(separator: "\n").map { "  \($0)\n" }.joined()
        swiftLint.ruleDetails[rule] = """
            Name (\(rule)): Description

            Configuration (YAML):

            \(options)
            Triggering Examples (violations are marked with '↓'):

            """
        // The app reads the default severity here. SwiftLint 0.65.1 gives every rule the same one in both.
        let severity = printed.split(separator: "\n").first { $0.hasPrefix("  severity: ") }
        let row = severity.map { "<tr>\n<td>\nseverity\n</td>\n<td>\n\($0.dropFirst(12))\n</td>\n</tr>\n" }
        swiftLint.ruleDocs[rule] = "# Name\n\nDescription\n\n\(row ?? "")"
        return try await RuleRegistry.fetchRuleDetailsHelper(
            identifier: rule,
            category: .lint,
            isOptIn: false,
            swiftLintCLI: swiftLint
        )
    }

    /// The options Rule Detail offers for `rule`.
    func requireOfferedOptions(of rule: String) async throws -> [RuleParameter] {
        guard let printed = try await printedRule(named: rule) else {
            throw StepFailure(
                "The app doesn't know the options of \(rule): the scenario needs "
                    + "\"Given SwiftLint prints these options of \(rule):\"."
            )
        }
        return printed.parameters ?? []
    }

    /// What the form shows for them: the values of the file, or of one it pulls in, where there are any.
    func shownOptions(of rule: String) throws -> RuleParameterValues {
        try RuleParameterValues(readFrom: requireConfigKnowingLinkedRules().settingsInEffect(of: rule))
    }

    /// The config that Rule Detail says has the rule's settings, or nil when it says nothing.
    func sourceOfSettings(of rule: String) throws -> LinkedSettingsSource? {
        try requireConfigKnowingLinkedRules().linkedSource(ofSettingsOf: rule)
    }
}
