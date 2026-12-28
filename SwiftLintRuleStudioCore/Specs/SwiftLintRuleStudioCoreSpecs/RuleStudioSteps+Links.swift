import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the links Import Config fetches.
extension RuleStudioSteps {
    static func defineLinks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("{word} has this file:") { @MainActor world, context in
            let text = try context.docString().content + "\n"
            world.answers[context.arguments[0].text] = .file(Data(text.utf8))
        }
        try registry.define("{word} has this file, saved as Latin-1:") { @MainActor world, context in
            let text = try context.docString().content + "\n"
            guard let data = text.data(using: .isoLatin1), String(data: data, encoding: .utf8) == nil else {
                throw StepFailure("The file has to have a letter that Latin-1 has and UTF-8 writes in another way.")
            }
            world.answers[context.arguments[0].text] = .file(data)
        }
        try registry.define("{word} doesn't answer in time") { @MainActor world, context in
            world.answers[context.arguments[0].text] = .timeout
        }
        try registry.define("the user fetches {word}") { @MainActor world, context in
            await world.fetch(context.arguments[0].text)
        }
        try registry.define("the user pastes {string} and fetches it") { @MainActor world, context in
            let pasted = context.arguments[0].text
            try expect(
                pasted != pasted.trimmingCharacters(in: .whitespaces),
                "Nothing is around the link. Without spaces the step is \"the user fetches …\"."
            )
            await world.fetch(pasted)
        }
        try defineLinkChecks(in: &registry)
    }

    private static func defineLinkChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Import Config fetches these links from:") { @MainActor _, context in
            try await checkLinks(against: context.dataTable(), columns: ["link", "address"])
        }
        try registry.define("Import Config refuses these links:") { @MainActor _, context in
            try await checkLinks(against: context.dataTable(), columns: ["link", "message"])
        }
        try registry.define("Import Config shows the fetched configuration:") { @MainActor world, context in
            try expectEqual(
                world.requireFetchedConfiguration(),
                context.docString().content + "\n",
                what: "The fetched configuration"
            )
        }
        try registry.define("Import Config says {string}") { @MainActor world, context in
            try expectEqual(world.requireFetchError(), context.arguments[0].text, what: "The message")
        }
        let invalidAtLine = "Import Config says that the file isn't valid YAML at line {int}"
        try registry.define(invalidAtLine) { @MainActor world, context in
            let message = try world.requireFetchError()
            let line = context.arguments[0].text
            // As "line 3", or "3:1" with the column.
            let pattern = "\\b(line \(line)\\b|\(line):[0-9])"
            let namesLine = message.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
            try expect(
                message.hasPrefix("The fetched content is not valid YAML") && namesLine,
                "The message doesn't say that, or doesn't name the line: \(message)"
            )
        }
    }

    /// Each link with the address the app fetches for it, or the message in place of one.
    private static func checkLinks(against table: DataTable, columns: [String]) async throws {
        let links = table.rows.dropFirst().compactMap(\.first)
        try expect(!links.isEmpty, "The table lists no links, so it checks nothing.")
        var actual: [[String]] = []
        for link in links {
            try await actual.append([link, RuleStudioWorld.address(for: link)])
        }
        try checkRows(actual, against: table, columns: columns, what: "What Import Config does with each link")
    }
}
