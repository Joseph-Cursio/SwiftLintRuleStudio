import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the Configuration Health Score.
extension RuleStudioSteps {
    static func defineHealth(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("health scores are graded:") { @MainActor _, context in
            try checkRows(
                gradeRanges(),
                against: context.dataTable(),
                columns: ["from", "to", "grade", "name"],
                what: "The grades"
            )
        }
        try registry.define("the health score changes:") { @MainActor world, context in
            try checkRows(
                world.healthChanges().map { [$0.part, $0.change] },
                against: context.dataTable(),
                columns: ["part", "change"],
                what: "What the change did to the health score"
            )
        }
        try registry.define("the health score doesn't change") { @MainActor world, _ in
            try expectNoRows(world.healthChanges().map { [$0.part, $0.change] }, what: "The health score")
        }
        try registry.define("the app recommends:") { @MainActor world, context in
            try checkRows(
                recommendations(in: world),
                against: context.dataTable(),
                columns: ["priority", "title"],
                what: "The recommendations"
            )
        }
        try registry.define("the app recommends nothing") { @MainActor world, _ in
            try expectNoRows(recommendations(in: world), what: "The Dashboard")
        }
        try registry.define("the recommendation {string} says {string}") { @MainActor world, context in
            let title = context.arguments[0].text
            let descriptions = try world.health().recommendations.filter { $0.title == title }.map(\.description)
            try expectEqual(
                descriptions.joined(separator: "\n"),
                context.arguments[1].text,
                what: "The recommendation"
            )
        }
    }

    private static func recommendations(in world: RuleStudioWorld) throws -> [[String]] {
        try world.health().recommendations.map { [$0.priority.displayName, $0.title] }
    }

    /// Every score there is, from 100 down, as one row for each run of the same grade.
    private static func gradeRanges() -> [[String]] {
        var rows: [[String]] = []
        for score in (0...100).reversed() {
            let grade = HealthGrade.from(score: score)
            if let last = rows.last, last[2] == grade.rawValue {
                rows[rows.count - 1][0] = "\(score)"
            } else {
                rows.append(["\(score)", "\(score)", grade.rawValue, grade.displayName])
            }
        }
        return rows
    }
}
