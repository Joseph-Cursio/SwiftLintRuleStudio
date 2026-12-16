import Gherkin
import SwiftLintRuleStudioCore

/// The steps about Import Config.
extension RuleStudioSteps {
    private static let modes: [String: ImportMode] = ["Merge": .merge, "Replace": .replace]

    static func defineImporting(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the project has no .swiftlint.yml") { @MainActor world, _ in
            try expect(world.config == nil, "The scenario has given the project a .swiftlint.yml already.")
        }
        try registry.define("a config to import:") { @MainActor world, context in
            world.configToImport = try context.docString().content + "\n"
        }
        try registry.define("the user imports it with {word}") { @MainActor world, context in
            try await world.importConfig(mode(named: context.arguments[0].text))
        }
        try registry.define("the import preview warns:") { @MainActor world, context in
            try await checkRows(
                world.importPreview().validationErrors.map { [$0] },
                against: context.dataTable(),
                columns: ["warning"],
                what: "The import preview"
            )
        }
        try registry.define("the import preview calls it valid") { @MainActor world, _ in
            try await expectNoRows(
                world.importPreview().validationErrors.map { [$0] },
                what: "The import preview"
            )
        }
        try registry.define("the import preview counts these changes for {word}:") { @MainActor world, context in
            let name = context.arguments[0].text
            guard let diff = try await world.importPreview().diffs[mode(named: name)] else {
                throw StepFailure("The import preview has no count for \(name).")
            }
            try checkRows(
                rows(of: diff, knowing: world.requireKnownRules()),
                against: context.dataTable(),
                columns: ["change"],
                what: "The import preview"
            )
        }
        try registry.define("the import preview has no count for {word}") { @MainActor world, context in
            let name = context.arguments[0].text
            let diff = try await world.importPreview().diffs[mode(named: name)]
            try expect(diff == nil, "The import preview has a count for \(name).")
        }
    }

    private static func mode(named name: String) throws -> ImportMode {
        guard let mode = modes[name] else {
            throw StepFailure("\"\(name)\" is no way to import. It is Merge or Replace.")
        }
        return mode
    }

    /// The lines under Changes from Current Config, in the order and the words `RuleChangeSummary` gives them.
    private static func rows(
        of diff: YAMLConfigurationEngine.ConfigDiff,
        knowing rules: [SwiftLintRuleStudioCore.Rule]
    ) throws -> [[String]] {
        guard let changes = diff.knowing(rules).changes else {
            throw StepFailure("The import preview has no summary of the changes to count.")
        }
        let counts = [
            (changes.turnedOn.count, "rule(s) turned on"),
            (changes.turnedOff.count, "rule(s) turned off"),
            (changes.settingsChanged.count, "rule(s) with changed settings"),
        ]
        return counts.filter { $0.0 > 0 }.map { ["\($0.0) \($0.1)"] }
            + (changes.pathChanges.isEmpty ? [] : [["Paths changed"]])
            + (changes.otherChanges.isEmpty ? [] : [["\(changes.otherChanges.count) other setting(s) changed"]])
    }
}
