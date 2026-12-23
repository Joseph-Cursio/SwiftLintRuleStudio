import Gherkin
import SwiftLintRuleStudioCore

/// The steps about Rule Audit.
extension RuleStudioSteps {
    static func defineAuditing(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the project's Swift files break these rules:") { @MainActor world, context in
            let table = try context.dataTable()
            try expect(table.header == ["file", "breaks"], "The table has to have the columns file and breaks.")
            let rows = table.rows.dropFirst()
            try expect(!rows.isEmpty, "The table lists no files.")
            try world.addSwiftFiles(rows.map { row in
                .init(path: row[0], breaks: row[1].split(separator: ", ").map(String.init))
            })
        }
        try registry.define("Rule Audit shows:") { @MainActor world, context in
            try await checkRows(
                world.audit().map(row(for:)),
                against: context.dataTable(),
                columns: ["rule", "violations", "files", "safe"],
                what: "Rule Audit"
            )
        }
        try registry.define("Rule Audit says about {word}:") { @MainActor world, context in
            let name = context.arguments[0].text
            guard let result = try await world.audit().first(where: { $0.ruleId == name }) else {
                throw StepFailure("Rule Audit has nothing about \(name): it is on, or SwiftLint doesn't have it here.")
            }
            guard case let .failed(reason?) = result.measurement else {
                throw StepFailure("Rule Audit's simulation of \(name) didn't fail.")
            }
            // The feature breaks a long message into lines, and the app shows it as one paragraph.
            let expected = try context.docString().content.split(separator: "\n").joined(separator: " ")
            try expectEqual(reason, expected, what: "What Rule Audit says")
        }
    }

    /// A rule's row, with the words of the app's Violations column for one that has no count.
    private static func row(for result: RuleImpactResult) -> [String] {
        let violations = switch result.measurement {
        case .measured: String(result.violationCount)
        case .failed: "Failed"
        case .unmeasurable: "Can't measure"
        }
        return [
            result.ruleId,
            violations,
            result.affectedFiles.sorted().joined(separator: ", "),
            result.isSafe ? "yes" : "no",
        ]
    }
}
