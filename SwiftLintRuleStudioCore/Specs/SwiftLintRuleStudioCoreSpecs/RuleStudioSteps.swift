import Gherkin
import SwiftLintCLISeam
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
        try registry.define("the project is in a temporary folder") { @MainActor world, _ in
            try world.move(to: .temporary)
        }
        try registry.define("the project is opened through a symlink") { @MainActor world, _ in
            try world.move(to: .throughSymlink)
        }
        try registry.define("the app is the Explorer edition") { @MainActor world, _ in
            world.mutualReferences = .usedOnEveryRun
        }
        try registry.define("the app repairs the file") { @MainActor world, _ in
            try world.repair()
        }
        try registry.define("the user turns on the {word} rule {word}") { @MainActor world, context in
            try world.turnOn(makeRule(namedIn: context.arguments))
        }
        try registry.define("the user turns off the {word} rule {word}") { @MainActor world, context in
            try world.turnOff([makeRule(namedIn: context.arguments)])
        }
        try registry.define("the user turns off these rules together:") { @MainActor world, context in
            try world.turnOff(makeRules(listedIn: context.dataTable()))
        }
        try defineChecks(in: &registry)
        try defineComparisons(in: &registry)
        try defineMigrations(in: &registry)
        try defineImporting(in: &registry)
        try defineLinks(in: &registry)
        try defineTemplates(in: &registry)
        try defineSaving(in: &registry)
        try defineOptions(in: &registry)
        try defineConfigMap(in: &registry)
        try defineHistory(in: &registry)
        try defineHealth(in: &registry)
        try defineAuditing(in: &registry)
        try defineViolations(in: &registry)
        try defineWorkspaces(in: &registry)
        try defineBranches(in: &registry)
        try definePullRequests(in: &registry)
        return registry
    }

    /// What the app says about the file's rule lists, and what is in the file.
    private static func defineChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("these rules run or not:") { @MainActor world, context in
            try checkRuns(under: world.requireConfigKnowingLinkedRules(), against: context.dataTable())
        }
        try registry.define("the app warns that SwiftLint ignores the file") { @MainActor world, _ in
            let problem = try ConfigRuleListsProblem(world.requireConfig())
            try expect(problem == .onlyRulesConflict, "The app \(describe(problem)).")
        }
        try defineIgnoredFile(in: &registry)
        try registry.define("the app warns that these rules are listed twice:") { @MainActor world, context in
            try checkListedTwice(under: world.requireConfig(), against: context.dataTable())
        }
        try registry.define("the app finds nothing to repair") { @MainActor world, _ in
            let problem = try ConfigRuleListsProblem(world.requireConfig())
            try expect(problem == nil, "The app \(describe(problem)).")
        }
        try registry.define("the app refuses, since only_rules would be empty") { @MainActor world, _ in
            try world.expectRefusal { if case .wouldEmptyOnlyRules = $0 { true } else { false } }
        }
        try registry.define("the app refuses, since SwiftLint ignores the file") { @MainActor world, _ in
            try world.expectRefusal { if case .onlyRulesConflict = $0 { true } else { false } }
        }
        try registry.define("the app refuses, since {word} decides") { @MainActor world, context in
            let name = context.arguments[0].text
            try world.expectRefusal { refusal in
                guard case let .decidedByChildConfigs(decided, _) = refusal else { return false }
                return Array(decided.keys) == [name]
            }
        }
        try registry.define("the .swiftlint.yml is now:") { @MainActor world, context in
            try expectEqual(
                rows: lines(of: world.requireText()),
                lines(of: context.docString().content + "\n"),
                what: "The .swiftlint.yml"
            )
        }
    }

    /// The warning for a file SwiftLint ignores that the app can't repair.
    private static func defineIgnoredFile(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        for (phrase, onEveryRun, appliesAlone) in [
            ("the file", true, false),
            ("the file on some runs", false, false),
            ("only what the file pulls in", true, true),
        ] {
            let warning = "the app warns that SwiftLint ignores \(phrase), since {string}"
            try registry.define(warning) { @MainActor world, context in
                let problem = try world.reasonToIgnoreFile()
                let isExpected = problem?.dropsOnEveryRun == onEveryRun
                    && problem?.explanation == context.arguments[0].text
                    && (problem?.rootAloneCause != nil) == appliesAlone
                try expect(isExpected, "The app \(describe(problem)).")
            }
        }
        try registry.define("the app doesn't warn that SwiftLint ignores the file") { @MainActor world, _ in
            let listsProblem = try ConfigRuleListsProblem(world.requireConfig())
            try expect(listsProblem != .onlyRulesConflict, "The app \(describe(listsProblem)).")
            let problem = try world.reasonToIgnoreFile()
            try expect(problem == nil, "The app \(describe(problem)).")
        }
    }

    private static func describe(_ problem: RootConfigurationProblem?) -> String {
        guard let problem else { return "gives no such reason for SwiftLint to ignore the file" }
        let ignored = problem.rootAloneCause != nil ? "only what the file pulls in" : "the file"
        return "warns that SwiftLint ignores \(ignored)\(problem.dropsOnEveryRun ? "" : " on some runs"), "
            + "since \"\(problem.explanation)\""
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

    /// Whether the table has exactly what the app shows, in its order.
    static func checkRows(_ rows: [[String]], against table: DataTable, columns: [String], what: String) throws {
        let header = table.header ?? []
        try expect(
            header == columns,
            "The table's columns are \(header.joined(separator: ", ")). "
                + "They have to be \(columns.joined(separator: ", "))."
        )
        try expectEqual(rows: rows, Array(table.rows.dropFirst()), what: what, header: header)
    }

    static func expectNoRows(_ rows: [[String]], what: String) throws {
        let entries = rows.map { $0.filter { !$0.isEmpty }.joined(separator: ": ") }
        try expect(rows.isEmpty, "\(what) shows \(entries.joined(separator: "; ")).")
    }

    /// `text` as rows of one cell, so a failure shows which lines differ.
    static func lines(of text: String) -> [[String]] {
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

    /// The rule a step's text names, its kind first.
    private static func makeRule(namedIn arguments: [ParameterValue]) throws -> SwiftLintRuleStudioCore.Rule {
        guard case let .word(kind) = arguments[0], case let .word(name) = arguments[1] else {
            throw StepFailure("The step has to name a rule's kind, then the rule.")
        }
        return try makeRule(named: name, kind: kind)
    }

    /// The rules of a table with the columns rule and kind.
    /// The rules a table lists. Only the health score needs to know their categories, so a table may leave them out.
    static func makeRules(listedIn table: DataTable) throws -> [SwiftLintRuleStudioCore.Rule] {
        let hasCategories = table.header == ["rule", "kind", "category"]
        try expect(
            hasCategories || table.header == ["rule", "kind"],
            "The table has to have the columns rule and kind, and may have a third, category."
        )
        let rows = table.rows.dropFirst()
        try expect(!rows.isEmpty, "The table lists no rules.")
        return try rows.map { try makeRule(named: $0[0], kind: $0[1], category: hasCategories ? $0[2] : "lint") }
    }

    /// A rule as the app's catalog has it. An analyzer rule is opt-in too, as `swiftlint rules` reports every one.
    /// The type is qualified because Gherkin has a `Rule` of its own, a feature file's `Rule:`.
    static func makeRule(
        named name: String,
        kind: String,
        category: String = "lint"
    ) throws -> SwiftLintRuleStudioCore.Rule {
        guard let listKind = kinds[kind] else {
            throw StepFailure("\"\(kind)\" is no kind of rule. A rule is standard, opt-in or analyzer.")
        }
        guard let ruleCategory = RuleCategory(rawValue: category) else {
            let categories = RuleCategory.allCases.map(\.rawValue).joined(separator: ", ")
            throw StepFailure("\"\(category)\" is no category. SwiftLint has these: \(categories).")
        }
        return SwiftLintRuleStudioCore.Rule(
            id: name,
            name: name,
            description: "",
            category: ruleCategory,
            isOptIn: listKind != .standard,
            isAnalyzer: listKind == .analyzer
        )
    }
}
