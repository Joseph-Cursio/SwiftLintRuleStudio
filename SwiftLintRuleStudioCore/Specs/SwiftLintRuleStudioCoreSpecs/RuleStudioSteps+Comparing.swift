import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the change summary and Compare Configs.
extension RuleStudioSteps {
    /// The columns of a table of changes: the section's title on screen, then the rule and the line under it. Most
    /// entries have only one of the two.
    private static let changeColumns = ["section", "rule", "line"]

    static func defineComparisons(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("SwiftLint has these rules:") { @MainActor world, context in
            try world.know(makeRules(listedIn: context.dataTable()))
        }
        try registry.define("the .swiftlint.yml becomes:") { @MainActor world, context in
            try world.replace(with: context.docString().content + "\n")
        }
        try registry.define("the .swiftlint.yml of {word}:") { @MainActor world, context in
            guard case let .word(name) = context.arguments[0] else {
                throw StepFailure("The step has to name a project.")
            }
            try world.addProject(named: name, yaml: context.docString().content + "\n")
        }
        try registry.define("the change summary shows:") { @MainActor world, context in
            try checkRows(
                rows(of: world.changeSummary()),
                against: context.dataTable(),
                columns: changeColumns,
                what: "The change summary"
            )
        }
        try registry.define("the change summary shows no change in what SwiftLint checks") { @MainActor world, _ in
            try expectNoRows(rows(of: world.changeSummary()), what: "The change summary")
        }
        try registry.define("Compare Configs shows:") { @MainActor world, context in
            try checkRows(
                rows(of: world.comparison()),
                against: context.dataTable(),
                columns: changeColumns,
                what: "Compare Configs"
            )
        }
        try registry.define("Compare Configs shows no differences") { @MainActor world, _ in
            try expectNoRows(rows(of: world.comparison()), what: "Compare Configs")
        }
    }

    /// The change summary's entries, in the order and under the titles `ConfigDiffSummaryView` gives them.
    private static func rows(of changes: ConfigChangeSummary) -> [[String]] {
        changes.turnedOn.map { ["Rules turned on", $0, ""] }
            + changes.turnedOff.map { ["Rules turned off", $0, ""] }
            + changes.settingsChanged.flatMap { change in
                change.details.map { ["Settings changed", change.ruleId, $0.text] }
            }
            + changes.pathChanges.map { ["Paths", "", $0.text] }
            + changes.otherChanges.map { ["Other changes", "", $0.text] }
    }

    /// Compare Configs' entries, in the order and under the titles `ConfigComparisonView` gives them.
    private static func rows(of result: ConfigComparisonResult) -> [[String]] {
        result.onlyInFirst.map { ["Runs only with Left", $0, ""] }
            + result.onlyInSecond.map { ["Runs only with Right", $0, ""] }
            + result.inBothDifferent.flatMap { diff in
                diff.differences.map { ["Set Differently", diff.ruleId, $0] }
            }
            + result.pathDifferences.map { ["Paths", "", $0] }
            + result.otherDifferences.map { ["Other Settings", "", $0] }
    }
}
