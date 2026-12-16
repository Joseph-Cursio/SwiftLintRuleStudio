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
            try check(rows(of: world.changeSummary()), against: context.dataTable(), what: "The change summary")
        }
        try registry.define("the change summary shows no change in what SwiftLint checks") { @MainActor world, _ in
            try expectNone(rows(of: world.changeSummary()), what: "The change summary")
        }
        try registry.define("Compare Configs shows:") { @MainActor world, context in
            try check(rows(of: world.comparison()), against: context.dataTable(), what: "Compare Configs")
        }
        try registry.define("Compare Configs shows no differences") { @MainActor world, _ in
            try expectNone(rows(of: world.comparison()), what: "Compare Configs")
        }
    }

    /// The change summary's entries, in the order and under the titles `ConfigDiffSummaryView` gives them.
    private static func rows(of changes: ConfigChangeSummary) -> [[String]] {
        changes.turnedOn.map { ["Rules turned on", $0, ""] }
            + changes.turnedOff.map { ["Rules turned off", $0, ""] }
            + changes.settingsChanged.flatMap { change in
                change.details.map { ["Settings changed", change.ruleId, $0] }
            }
            + changes.pathChanges.map { ["Paths", "", $0] }
            + changes.otherChanges.map { ["Other changes", "", $0] }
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

    /// Whether the table has exactly the app's entries, in its order.
    private static func check(_ rows: [[String]], against table: DataTable, what: String) throws {
        let header = table.header ?? []
        try expect(
            header == changeColumns,
            "The table's columns are \(header.joined(separator: ", ")). "
                + "They have to be \(changeColumns.joined(separator: ", "))."
        )
        try expectEqual(rows: rows, Array(table.rows.dropFirst()), what: what, header: header)
    }

    private static func expectNone(_ rows: [[String]], what: String) throws {
        let entries = rows.map { $0.filter { !$0.isEmpty }.joined(separator: ": ") }
        try expect(rows.isEmpty, "\(what) shows \(entries.joined(separator: "; ")).")
    }
}
