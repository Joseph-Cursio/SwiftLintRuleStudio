import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the Migration Assistant and Version Check.
extension RuleStudioSteps {
    static func defineMigrations(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("SwiftLint {word} is installed") { @MainActor world, context in
            try world.install(version(in: context.arguments))
        }
        try registry.define("the user applies the migration from SwiftLint {word}") { @MainActor world, context in
            try world.migrate(from: version(in: context.arguments))
        }
        try registry.define("the user fixes the renamed rule {word} in Version Check") { @MainActor world, context in
            guard case let .word(name) = context.arguments[0] else {
                throw StepFailure("The step has to name a rule.")
            }
            try world.fixRename(of: name)
        }
        try registry.define("the Migration Assistant, from SwiftLint {word}, plans:") { @MainActor world, context in
            let plan = try world.migrationPlan(from: version(in: context.arguments))
            try checkRows(
                rows(of: plan),
                against: context.dataTable(),
                columns: ["tag", "step"],
                what: "The migration plan"
            )
        }
        try registry.define("the Migration Assistant, from SwiftLint {word}, plans nothing") { @MainActor world, step in
            let plan = try world.migrationPlan(from: version(in: step.arguments))
            try expectNoRows(rows(of: plan), what: "The migration plan")
        }
        try defineVersionCheck(in: &registry)
    }

    private static func defineVersionCheck(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Version Check reports:") { @MainActor world, context in
            try checkRows(
                rows(of: world.compatibilityReport()),
                against: context.dataTable(),
                columns: ["section", "rule", "label"],
                what: "Version Check"
            )
        }
        try registry.define("Version Check finds no issues") { @MainActor world, _ in
            try expectNoRows(rows(of: world.compatibilityReport()), what: "Version Check")
        }
        try registry.define("Version Check offers these rules as new or not:") { @MainActor world, context in
            try checkNewRules(offeredBy: world.compatibilityReport(), against: context.dataTable())
        }
    }

    private static func version(in arguments: [ParameterValue]) throws -> String {
        guard case let .word(version) = arguments[0], version.contains(".") else {
            throw StepFailure("The step has to name a version of SwiftLint, such as 0.65.1.")
        }
        return version
    }

    /// The plan's steps in the order `MigrationAssistantView` lists them, each with the tag beside it.
    private static func rows(of plan: MigrationPlan) -> [[String]] {
        plan.steps.map { [$0.canAutoApply ? "Auto" : "Manual", $0.description] }
    }

    /// The issues under the titles, in the order and with the labels `VersionCompatibilityView` gives them.
    private static func rows(of report: CompatibilityReport) -> [[String]] {
        report.removedRules.map { ["Removed Rules", $0.ruleId, "Removed in \($0.removedInVersion)"] }
            + report.deprecatedRules.map { ["Deprecated Rules", $0.ruleId, $0.replacement.map { "Use: \($0)" } ?? ""] }
            + report.renamedRules.map { ["Renamed Rules", $0.oldRuleId, "→ \($0.newRuleId)"] }
    }

    /// Whether Version Check lists each of the table's rules under New Rules Available, one row for each rule.
    private static func checkNewRules(offeredBy report: CompatibilityReport, against table: DataTable) throws {
        let header = table.header ?? []
        try expect(header == ["rule", "offered"], "The table has to have two columns, rule and offered.")
        let expected = Array(table.rows.dropFirst())
        try expect(!expected.isEmpty, "The table lists no rules, so it checks nothing.")
        let actual = expected.map { row in
            [row[0], report.availableNewRules.contains(row[0]) ? "yes" : "no"]
        }
        try expectEqual(rows: actual, expected, what: "Whether each rule is offered as new", header: header)
    }
}
