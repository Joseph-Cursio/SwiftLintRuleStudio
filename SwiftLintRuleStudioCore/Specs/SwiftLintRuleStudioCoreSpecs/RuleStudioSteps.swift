import Gherkin
import SwiftLintRuleStudioCore

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md lists. A new phrase goes in both.
enum RuleStudioSteps {
    /// The columns of `Then these rules run or not:`, in the order a table has them.
    private static let runColumns = ["rule", "kind", "runs"]

    /// A rule's kind as a feature writes it.
    private static let kinds: [String: RuleListKind] = [
        "standard": .standard,
        "opt-in": .optIn,
        "analyzer": .analyzer,
    ]

    /// The step bodies run on the main actor, which `YAMLConfigurationEngine.parse(_:)` is isolated to.
    static func registry() throws -> StepRegistry<RuleStudioWorld> {
        var registry = StepRegistry<RuleStudioWorld>()
        try registry.define("the .swiftlint.yml:") { @MainActor world, context in
            try world.write(context.docString().content)
        }
        try registry.define("these rules run or not:") { @MainActor world, context in
            try checkRuns(under: world.requireConfig(), against: context.dataTable())
        }
        return registry
    }

    /// Whether the app says each of the table's rules runs under `config`, one row for each rule.
    private static func checkRuns(
        under config: YAMLConfigurationEngine.YAMLConfig,
        against table: DataTable
    ) throws {
        let header = table.header ?? []
        try expect(
            header == runColumns,
            "The table's columns are \(header.joined(separator: ", ")). "
                + "They have to be \(runColumns.joined(separator: ", "))."
        )
        let expected = Array(table.rows.dropFirst())
        try expect(!expected.isEmpty, "The table lists no rules, so it checks nothing.")
        let actual = try expected.map { row in
            let rule = try makeRule(named: row[0], kind: row[1])
            let runs = RuleEnablementResolver.isRuleEnabled(rule, config: config)
            return [row[0], row[1], runs ? "yes" : "no"]
        }
        try expectEqual(rows: actual, expected, what: "Whether each rule runs", header: header)
    }

    /// A rule as the app's catalog has it. An analyzer rule is opt-in too, as `swiftlint rules` reports every one.
    /// The type is qualified because Gherkin has a `Rule` of its own, a feature file's `Rule:`.
    private static func makeRule(named name: String, kind: String) throws -> SwiftLintRuleStudioCore.Rule {
        guard let listKind = kinds[kind] else {
            throw StepFailure("\"\(kind)\" is no kind of rule. A rule is standard, opt-in or analyzer.")
        }
        return SwiftLintRuleStudioCore.Rule(
            id: name,
            name: name,
            description: "",
            category: .lint,
            isOptIn: listKind != .standard,
            isAnalyzer: listKind == .analyzer
        )
    }
}
