import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The steps about backups and Version History.
extension RuleStudioSteps {
    private static let backupColumns = ["taken", "file"]

    static func defineHistory(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("it is {word}") { @MainActor world, context in
            world.now = try AppClock.time(context.arguments[0].text)
        }
        try registry.define("the project folder has these backups:") { @MainActor world, context in
            let table = try context.dataTable()
            try expect(table.header == backupColumns, "The table has to have two columns, taken and file.")
            for row in table.rows.dropFirst() {
                try world.leaveBackup(of: row[1], taken: row[0])
            }
        }
        try registry.define("nothing can go to the Trash") { @MainActor world, _ in
            world.trashWorks = false
        }
        try registry.define("each minute the user saves line_length, from {int} to {int}") { @MainActor world, step in
            guard case let .int(first) = step.arguments[0],
                  case let .int(last) = step.arguments[1],
                  first <= last else {
                throw StepFailure("The first number can't be larger than the last.")
            }
            for number in first...last {
                world.now.addTimeInterval(60)
                try world.changeSettings(of: "line_length") { $0.parameters = ["warning": AnyCodable(number)] }
            }
        }
        try registry.define("the user restores the backup from {word}") { @MainActor world, context in
            try world.restoreBackup(from: context.arguments[0].text)
        }
        try registry.define("the user keeps only the last {int} backups") { @MainActor world, context in
            guard case let .int(count) = context.arguments[0], [5, 10, 20].contains(count) else {
                throw StepFailure("The app offers to keep the last 5, 10 or 20 backups.")
            }
            try world.prune(keeping: count)
        }
        try registry.define("the user moves the backups out of the project") { @MainActor world, _ in
            try world.moveBackupsOutOfProject()
        }
        try defineHistoryChecks(in: &registry)
    }

    private static func defineHistoryChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Version History lists these backups:") { @MainActor world, context in
            try checkRows(
                world.listedBackups().map { [$0.taken, $0.text] },
                against: context.dataTable(),
                columns: backupColumns,
                what: "Version History"
            )
        }
        try registry.define("Version History lists no backups") { @MainActor world, _ in
            try expectNoRows(world.listedBackups().map { [$0.taken, $0.text] }, what: "Version History")
        }
        try registry.define("Version History lists {int} backups") { @MainActor world, context in
            let count = try world.listedBackups().count
            try expectEqual("\(count)", context.arguments[0].text, what: "The number of backups")
        }
        try registry.define("Version History has a backup of these files or not:") { @MainActor world, context in
            try checkBackedUp(world.listedBackups().map(\.text), against: context.dataTable())
        }
        try registry.define("the project folder has {int} backups") { @MainActor world, context in
            let count = try world.backupsInProject()
            try expectEqual("\(count)", context.arguments[0].text, what: "The number of backups in the project folder")
        }
    }

    /// Whether Version History has a backup with each of the table's texts, one row for each.
    private static func checkBackedUp(_ texts: [String], against table: DataTable) throws {
        let header = table.header ?? []
        try expect(header == ["file", "listed"], "The table has to have two columns, file and listed.")
        let expected = Array(table.rows.dropFirst())
        try expect(!expected.isEmpty, "The table lists no files, so it checks nothing.")
        let actual = expected.map { [$0[0], texts.contains($0[0]) ? "yes" : "no"] }
        try expectEqual(rows: actual, expected, what: "Whether each file is backed up", header: header)
    }
}
