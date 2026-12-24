import Gherkin
import SwiftLintRuleStudioCore

/// The steps about saving a rule's severity and options.
extension RuleStudioSteps {
    static func defineSaving(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the user sets the severity of {word} to {word}") { @MainActor world, context in
            let severity = try severity(named: context.arguments[1].text)
            try world.setSeverity(severity, of: [makeRule(named: context.arguments[0].text, kind: "standard")])
        }
        try registry.define("the user sets the severity of these rules to {word}:") { @MainActor world, context in
            let severity = try severity(named: context.arguments[0].text)
            try world.setSeverity(severity, of: makeRules(listedIn: context.dataTable()))
        }
        try registry.define("the app leaves out these rules, since they are off:") { @MainActor world, context in
            try checkRows(
                world.takeLeftOut().map { [$0] },
                against: context.dataTable(),
                columns: ["rule"],
                what: "The rules the app leaves out"
            )
        }
        try registry.define("the user saves these settings of {word}:") { @MainActor world, context in
            let changes = try settings(in: context.dataTable())
            let rule = context.arguments[0].text
            let printed = try await world.printedRule(named: rule)
            let hasSettings = try world.requireConfigKnowingLinkedRules().settingsInEffect(of: rule) != nil
            try world.changeSettings(of: rule, parameters: printed?.parameters) { settings in
                if !hasSettings {
                    settings.severity = printed?.defaultSeverity
                }
                try change(&settings, of: rule, by: changes, printed: printed)
            }
        }
        try registry.define("the app refuses, since {word} has the settings of {word}") { @MainActor world, context in
            let (name, rule) = (context.arguments[0].text, context.arguments[1].text)
            try world.expectRefusal { refusal in
                guard case let .settingsDecidedByChildConfigs(decided) = refusal else { return false }
                return decided == [name: [rule]]
            }
        }
    }

    /// Makes `changes` to the `settings` of `rule` as Rule Detail does. Without `printed`, what SwiftLint prints about
    /// the rule, any option will do.
    private static func change(
        _ settings: inout RuleConfiguration,
        of rule: String,
        by changes: [(name: String, value: String?)],
        printed: SwiftLintRuleStudioCore.Rule?
    ) throws {
        let severity = settings.severity
        let original = RuleParameterValues(readFrom: settings)
        var shown = original
        for (name, value) in changes {
            if name == "severity" {
                settings.severity = value.flatMap { Severity(rawValue: $0) }
            } else if let printed {
                try change(name, to: value, in: &shown, among: printed.parameters ?? [])
            } else {
                // Rule Detail can write a level that is the default.
                try expect(
                    value != nil || !["warning", "error"].contains(name),
                    "The app doesn't know the default of \(name): the scenario needs "
                        + "\"Given SwiftLint prints these options of \(rule):\"."
                )
                // What Rule Detail writes for an entry depends on the list's default.
                try expect(
                    value.flatMap(list) == nil,
                    "The app doesn't know what the entries of \(name) are: the scenario needs "
                        + "\"Given SwiftLint prints these options of \(rule):\"."
                )
                shown.values[name] = value.map(option)
            }
        }
        // The pane has nothing to save then, though the file can have a default that a save would take out.
        let defaults = Dictionary(uniqueKeysWithValues: (printed?.parameters ?? []).map { ($0.name, $0.defaultValue) })
        let edited = shown.values.filter { name, value in original.values[name] != nil || value != defaults[name] }
        try expect(
            edited != original.values || settings.severity != severity,
            "The file has these settings for \(rule) already, so there is nothing to save."
        )
        settings.parameters = shown.values
    }

    /// The table's rows, each a setting and its new value, or nil to go back to SwiftLint's default.
    private static func settings(in table: DataTable) throws -> [(name: String, value: String?)] {
        try expect(table.header == ["setting", "value"], "The table has to have two columns, setting and value.")
        let rows = table.rows.dropFirst()
        try expect(!rows.isEmpty, "The table lists no settings.")
        return try rows.map { row in
            if row[0] == "severity", !row[1].isEmpty {
                _ = try severity(named: row[1])
            }
            return (row[0], row[1].isEmpty ? nil : row[1])
        }
    }

    private static func severity(named name: String) throws -> Severity {
        guard let severity = Severity(rawValue: name) else {
            throw StepFailure("\"\(name)\" is no severity. It is warning or error.")
        }
        return severity
    }

    /// An option's value as Rule Detail's form gives it: a number, a switch or text.
    private static func option(_ text: String) -> AnyCodable {
        if let number = Int(text) {
            return AnyCodable(number)
        }
        if let isOn = Bool(text) {
            return AnyCodable(isOn)
        }
        return AnyCodable(text)
    }
}
