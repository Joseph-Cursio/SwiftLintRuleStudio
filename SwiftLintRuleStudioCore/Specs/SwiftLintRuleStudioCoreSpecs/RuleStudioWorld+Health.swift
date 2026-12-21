import Gherkin
import SwiftLintRuleStudioCore

/// The Configuration Health Score, as the Dashboard shows it.
extension RuleStudioWorld {
    /// The health of the file as it is.
    func health() throws -> ConfigHealthReport {
        try ConfigurationHealthAnalyzer().analyze(
            config: requireConfigKnowingLinkedRules(),
            knownRules: requireKnownRules()
        )
    }

    /// What the last change to the file did to the score, then to each of its parts. What didn't move is left out.
    func healthChanges() throws -> [(part: String, change: String)] {
        let after = try health()
        guard let previous else {
            throw StepFailure("The .swiftlint.yml hasn't changed, so its health score hasn't either.")
        }
        let known = ConfigTreeDiscovery.knowingLinkedRules(previous, at: files.config)
        let before = try ConfigurationHealthAnalyzer().analyze(config: known, knownRules: requireKnownRules())
        return zip(Self.scores(in: before), Self.scores(in: after)).compactMap { old, new in
            old.score == new.score ? nil : (new.name, new.score > old.score ? "up" : "down")
        }
    }

    private static func scores(in report: ConfigHealthReport) -> [(name: String, score: Int)] {
        [("Health Score", report.score)] + report.breakdown.details.map { ($0.name, $0.score) }
    }
}
