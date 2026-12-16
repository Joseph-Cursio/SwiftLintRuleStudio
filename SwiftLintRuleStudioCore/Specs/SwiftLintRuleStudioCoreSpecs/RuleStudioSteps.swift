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
            // A doc string has no line break after its last line, and a file does.
            try world.write(context.docString().content + "\n")
        }
        try registry.define("the app repairs the file") { @MainActor world, _ in
            try world.repair()
        }
        try registry.define("these rules run or not:") { @MainActor world, context in
            try checkRuns(under: world.requireConfig(), against: context.dataTable())
        }
        try registry.define("the app warns that SwiftLint ignores the file") { @MainActor world, _ in
            let problem = try ConfigRuleListsProblem(world.requireConfig())
            try expect(problem == .onlyRulesConflict, "The app \(describe(problem)).")
        }
        try registry.define("the app warns that these rules are listed twice:") { @MainActor world, context in
            try checkListedTwice(under: world.requireConfig(), against: context.dataTable())
        }
        try registry.define("the app finds nothing to repair") { @MainActor world, _ in
            let problem = try ConfigRuleListsProblem(world.requireConfig())
            try expect(problem == nil, "The app \(describe(problem)).")
        }
        try registry.define("the .swiftlint.yml is now:") { @MainActor world, context in
            _ = try world.requireConfig()
            try expectEqual(
                rows: lines(of: world.text ?? ""),
                lines(of: context.docString().content + "\n"),
                what: "The .swiftlint.yml"
            )
        }
        return registry
    }

    /// What the app's warning about the rule lists says, to follow "The app".
    private static func describe(_ problem: ConfigRuleListsProblem?) -> String {
        switch problem {
        case .onlyRulesConflict:
            "warns that SwiftLint ignores the file"

        case let .analyzerRulesInOnlyRules(rules):
            "warns that these rules are listed twice: \(rules.joined(separator: ", "))"

        case nil:
            "finds nothing to repair"
        }
    }

    /// Whether the app's warning names exactly the table's rules, in that order.
    private static func checkListedTwice(
        under config: YAMLConfigurationEngine.YAMLConfig,
        against table: DataTable
    ) throws {
        let header = table.header ?? []
        try expect(header == ["rule"], "The table has to have one column, rule.")
        let problem = ConfigRuleListsProblem(config)
        guard case let .analyzerRulesInOnlyRules(rules) = problem else {
            throw StepFailure("The app \(describe(problem)).")
        }
        try expectEqual(
            rows: rules.map { [$0] },
            Array(table.rows.dropFirst()),
            what: "The rules the app says are listed twice",
            header: header
        )
    }

    /// `text` as rows of one cell, so a failure shows which lines differ.
    private static func lines(of text: String) -> [[String]] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { [String($0)] }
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
