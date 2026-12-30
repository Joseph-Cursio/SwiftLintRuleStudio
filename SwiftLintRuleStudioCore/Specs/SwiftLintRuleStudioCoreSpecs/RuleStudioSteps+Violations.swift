import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The steps about Violations, and the counts the Dashboard and Rule Detail take from it.
extension RuleStudioSteps {
    static func defineViolations(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the user analyzes the project, and SwiftLint reports:") { @MainActor world, context in
            try await world.analyze(reporting: reportedViolations(in: context.dataTable()))
        }
        try registry.define("the user analyzes the project, and SwiftLint reports nothing") { @MainActor world, _ in
            try await world.analyze(reporting: [])
        }
        try registry.define("the user analyzes the project, and SwiftLint fails") { @MainActor world, _ in
            try await world.analyze(reporting: nil)
        }
        try registry.define("the user opens the project, and the app runs SwiftLint") { @MainActor world, _ in
            try world.openProjectRunningSwiftLint()
        }
        try registry.define("the user suppresses {word} at {word}, since {string}") { @MainActor world, context in
            let words = context.arguments.map(\.text)
            try await world.suppress(words[0], at: ViolationPlace(words[1]), reason: words[2])
        }
        try registry.define("the user marks {word} at {word} as resolved") { @MainActor world, context in
            let words = context.arguments.map(\.text)
            try await world.resolve(words[0], at: ViolationPlace(words[1]))
        }
        try registry.define("the user unsuppresses {word} at {word}") { @MainActor world, context in
            let words = context.arguments.map(\.text)
            try await world.unsuppress(words[0], at: ViolationPlace(words[1]))
        }
        try registry.define("the user reopens {word} at {word}") { @MainActor world, context in
            let words = context.arguments.map(\.text)
            try await world.reopen(words[0], at: ViolationPlace(words[1]))
        }
        try registry.define("the user quits the app and opens the project again") { @MainActor world, _ in
            try world.relaunch()
        }
        try registry.define("the user opens {int} other projects, then this one again") { @MainActor world, context in
            guard case let .int(count) = context.arguments[0], count > 0 else {
                throw StepFailure("The user has to open at least one other project.")
            }
            try world.openOtherProjects(count)
        }
        try defineViolationChecks(in: &registry)
    }

    private static func defineViolationChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Violations lists:") { @MainActor world, context in
            try await checkViolations(world.storedViolations(), against: context.dataTable())
        }
        try registry.define("Violations lists nothing") { @MainActor world, _ in
            let rows = try await world.storedViolations().map { [$0.violation.ruleID, $0.place.text] }
            try expectNoRows(rows, what: "Violations")
        }
        try registry.define("the Dashboard shows {word} for Errors and {word} for Warnings") { @MainActor world, step in
            let counts = try await world.dashboardCounts()
            try expectEqual(counts.errors, step.arguments[0].text, what: "Errors")
            try expectEqual(counts.warnings, step.arguments[1].text, what: "Warnings")
        }
        try registry.define("Rule Detail shows {string} for the violations of {word}") { @MainActor world, step in
            let count = try await world.ruleDetailCount(of: step.arguments[1].text)
            try expectEqual(count, step.arguments[0].text, what: "Current Violations")
        }
        try registry.define("the app says that the counts are from before, as the last analysis failed") { world, _ in
            let failure = try await world.analysisFailure()
            try expect(failure != nil, "The last analysis didn't fail, so the app says no such thing.")
        }
        try registry.define("the app says SwiftLint fails the project: {string}") { @MainActor world, step in
            guard let message = try world.warningThresholdBanner() else {
                throw StepFailure("The app doesn't say that SwiftLint fails the project.")
            }
            try expectEqual(message, step.arguments[0].text, what: "The app's banner")
        }
        try registry.define("the app doesn't say SwiftLint fails the project") { @MainActor world, _ in
            let message = try world.warningThresholdBanner()
            try expect(message == nil, "The app says SwiftLint fails the project: \(message ?? "").")
        }
    }

    /// What SwiftLint reports, one row for each violation. A row about no file has an empty cell under `at`.
    private static func reportedViolations(in table: DataTable) throws -> [ReportedViolation] {
        let header = try columns(of: table, required: ["rule", "at"], optional: ["severity", "message", "code"])
        let rows = table.rows.dropFirst()
        try expect(!rows.isEmpty, "The table lists no violations. There is a step for a report of nothing.")
        return try rows.map { row in
            let cells = Dictionary(zip(header, row)) { first, _ in first }
            let rule = cells["rule"] ?? ""
            let place = cells["at"] ?? ""
            let severity = cells["severity"] ?? "warning"
            try expect(["warning", "error"].contains(severity), "SwiftLint has no severity \(severity).")
            return try ReportedViolation(
                rule: rule,
                place: place.isEmpty ? nil : ViolationPlace(place),
                severity: severity,
                message: cells["message"] ?? "Breaks \(rule)",
                code: cells["code"]
            )
        }
    }

    /// Whether the table has exactly the violations listed. Of the columns a table may leave out, only those it has are
    /// checked.
    private static func checkViolations(
        _ listed: [(place: ViolationPlace, violation: Violation)],
        against table: DataTable
    ) throws {
        let header = try columns(
            of: table,
            required: ["rule", "at", "mark"],
            optional: ["severity", "message", "found"]
        )
        let rows = listed.map { place, violation in
            header.map { column in
                switch column {
                case "rule": violation.ruleID
                case "at": place.text
                case "mark": mark(on: violation)
                case "severity": violation.severity.rawValue
                case "message": violation.message
                default: AppClock.text(violation.detectedAt)
                }
            }
        }
        try expectEqual(rows: rows, Array(table.rows.dropFirst()), what: "Violations", header: header)
    }

    /// The labels the app shows on `violation`, with the reason for a suppressed one.
    private static func mark(on violation: Violation) -> String {
        let suppressed = violation.suppressed ? "Suppressed: \(violation.suppressionReason ?? "")" : nil
        return [suppressed, violation.resolvedAt.map { _ in "Resolved" }].compactMap(\.self).joined(separator: ", ")
    }

    /// The table's columns, which have to be the required ones, then any of the optional ones.
    private static func columns(of table: DataTable, required: [String], optional: [String]) throws -> [String] {
        let header = table.header ?? []
        let extra = header.dropFirst(required.count)
        try expect(
            header.starts(with: required) && Set(extra).count == extra.count && extra.allSatisfy(optional.contains),
            "The table's columns are \(header.joined(separator: ", ")). They have to be "
                + "\(required.joined(separator: ", ")), then any of \(optional.joined(separator: ", "))."
        )
        return header
    }
}
