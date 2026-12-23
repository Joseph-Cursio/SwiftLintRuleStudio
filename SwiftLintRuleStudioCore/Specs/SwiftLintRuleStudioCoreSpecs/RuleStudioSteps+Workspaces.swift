import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The steps about opening projects, and the changes that aren't saved when the user leaves one.
extension RuleStudioSteps {
    /// The buttons of the app's question.
    private static let answers: [String: UnsavedChanges.Answer] = [
        "Save": .save,
        "Don't Save": .discard,
        "Cancel": .cancel,
    ]

    static func defineWorkspaces(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try defineFolders(in: &registry)
        try defineLeaving(in: &registry)
        try defineWorkspaceChecks(in: &registry)
        try defineCustomRuleWarning(in: &registry)
        try registry.define("the user removes {word} from Recent Workspaces") { @MainActor world, context in
            try world.removeFromRecent(context.arguments[0].text)
        }
        try registry.define("the user clears Recent Workspaces") { @MainActor world, _ in
            try world.clearRecent()
        }
        try registry.define("the user creates the default .swiftlint.yml") { @MainActor world, _ in
            try world.createDefaultConfig()
        }
        try registry.define("the user turns on the {word} rule {word}, without saving") { @MainActor world, step in
            try world.edit(makeRule(named: step.arguments[1].text, kind: step.arguments[0].text), turningOn: true)
        }
        try registry.define("the user turns off the {word} rule {word}, without saving") { @MainActor world, step in
            try world.edit(makeRule(named: step.arguments[1].text, kind: step.arguments[0].text), turningOn: false)
        }
        try registry.define("the user saves the change to {word}") { @MainActor world, context in
            try world.saveEdit(of: context.arguments[0].text)
        }
        try registry.define("the user previews the repair, without saving") { @MainActor world, _ in
            try world.previewRepair()
        }
    }

    /// The warning above the sections, which `CustomRuleNameBanner` shows.
    private static func defineCustomRuleWarning(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the user dismisses the warning about custom rules") { @MainActor world, _ in
            try world.dismissCustomRuleWarning()
        }
        let warns = "the app warns that these custom rules have a SwiftLint rule's name:"
        try registry.define(warns) { @MainActor world, context in
            let rows = try world.customRulesWarnedAbout().map { [$0.ruleIdentifier] }
            try checkRows(rows, against: context.dataTable(), columns: ["rule"], what: "The app's warning")
        }
        try registry.define("the app warns about no custom rule") { @MainActor world, _ in
            try expectNoRows(world.customRulesWarnedAbout().map { [$0.ruleIdentifier] }, what: "The app's warning")
        }
    }

    private static func defineFolders(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("these Swift projects:") { @MainActor world, context in
            for name in try folders(in: context.dataTable()) {
                try world.files.write("// swift-tools-version: 6.0\n", to: "../\(name)/Package.swift")
            }
        }
        try registry.define("the folder {word} has only the file {word}") { @MainActor world, context in
            let name = context.arguments[0].text
            try expect(!world.files.hasFolder(named: name), "There is a folder \(name) already.")
            try world.files.write("", to: "../\(name)/\(context.arguments[1].text)")
        }
        try registry.define("the folder {word} is moved away") { @MainActor world, context in
            try world.files.moveAway(context.arguments[0].text)
        }
        try registry.define("the folder {word} is back") { @MainActor world, context in
            try world.files.moveBack(context.arguments[0].text)
        }
    }

    private static func defineLeaving(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the user opens {word}") { @MainActor world, context in
            try world.open(context.arguments[0].text)
        }
        try registry.define("the user opens {word}, and answers {string}") { @MainActor world, context in
            try world.open(context.arguments[0].text, answering: answer(context.arguments[1].text))
        }
        try registry.define("the user opens these projects in turn:") { @MainActor world, context in
            for name in try folders(in: context.dataTable()) {
                try world.open(name)
            }
        }
        try registry.define("the user quits the app") { @MainActor world, _ in
            try world.quit()
        }
        try registry.define("the user quits the app, and answers {string}") { @MainActor world, context in
            try world.quit(answering: answer(context.arguments[0].text))
        }
        try registry.define("the user starts the app again") { @MainActor world, _ in
            try world.start()
        }
    }

    private static func defineWorkspaceChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the app opens a folder with only this file in it or not:") { @MainActor world, context in
            let table = try context.dataTable()
            let columns = ["file", "opens"]
            let files = table.rows.dropFirst().map { $0[0] }
            try expect(!files.isEmpty, "The table lists no files, so it checks nothing.")
            let rows = try files.map { [$0, try world.opensFolder(withOnly: $0) ? "yes" : "no"] }
            try checkRows(rows, against: table, columns: columns, what: "Whether the app opens each folder")
        }
        try registry.define("the app has {word} open") { @MainActor world, context in
            guard let name = try world.openProjectName() else {
                throw StepFailure("The app has no project open.")
            }
            try expectEqual(name, context.arguments[0].text, what: "The open project")
        }
        try registry.define("the app has no project open") { @MainActor world, _ in
            let name = try world.openProjectName()
            try expect(name == nil, "The app has \(name ?? "") open.")
        }
        try registry.define("the app can't open {word}: {string}") { @MainActor world, context in
            let refused = try world.takeRefusedFolder()
            try expectEqual(refused.folder, context.arguments[0].text, what: "The folder the app can't open")
            try expectEqual(refused.message, context.arguments[1].text, what: "What the app says")
        }
        try registry.define("the app asked about these changes to {word}:") { @MainActor world, context in
            try world.requireNothingRefused()
            guard let question = world.leaving.question else {
                throw StepFailure("The app asked nothing.")
            }
            try expectEqual(question.project, context.arguments[0].text, what: "The project the app asked about")
            let rows = question.changes.map { [$0] }
            try checkRows(rows, against: context.dataTable(), columns: ["change"], what: "The app's question")
        }
        try defineProjectChecks(in: &registry)
    }

    /// What the app shows about projects besides the open one's name, and what is in their files.
    private static func defineProjectChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Recent Workspaces lists:") { @MainActor world, context in
            let rows = try world.recentWorkspaces().map { [$0] }
            try checkRows(rows, against: context.dataTable(), columns: ["folder"], what: "Recent Workspaces")
        }
        try registry.define("Recent Workspaces lists nothing") { @MainActor world, _ in
            try expectNoRows(world.recentWorkspaces().map { [$0] }, what: "Recent Workspaces")
        }
        try registry.define("the app offers to create the .swiftlint.yml") { @MainActor world, _ in
            try expect(world.offersToCreateConfig(), "The app doesn't offer to create the .swiftlint.yml.")
        }
        try registry.define("the app doesn't offer to create the .swiftlint.yml") { @MainActor world, _ in
            try expect(!world.offersToCreateConfig(), "The app offers to create the .swiftlint.yml.")
        }
        try registry.define("the file {word} is still:") { @MainActor world, context in
            try world.requireNothingRefused()
            let name = context.arguments[0].text
            try expectEqual(
                rows: lines(of: world.files.read(name)),
                lines(of: context.docString().content + "\n"),
                what: name
            )
        }
    }

    private static func answer(_ text: String) throws -> UnsavedChanges.Answer {
        guard let answer = answers[text] else {
            throw StepFailure("\"\(text)\" is no answer. The app offers Save, Don't Save and Cancel.")
        }
        return answer
    }

    /// The folders a table with one column lists.
    private static func folders(in table: DataTable) throws -> [String] {
        try expect(table.header == ["folder"], "The table has to have one column, folder.")
        let names = table.rows.dropFirst().map { $0[0] }
        try expect(!names.isEmpty, "The table lists no folders.")
        return Array(names)
    }
}
