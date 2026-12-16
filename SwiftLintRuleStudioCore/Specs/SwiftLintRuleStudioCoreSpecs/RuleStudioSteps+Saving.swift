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
            try world.changeSettings(of: context.arguments[0].text) { settings in
                for (name, value) in changes {
                    if name == "severity" {
                        settings.severity = value.flatMap { Severity(rawValue: $0) }
                        continue
                    }
                    settings.parameters = settings.parameters ?? [:]
                    settings.parameters?[name] = value.map(option)
                }
                if settings.parameters?.isEmpty == true {
                    settings.parameters = nil
                }
            }
        }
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

    /// An option's value as Rule Detail's form gives it: a number, a switch, a list of text, or text.
    private static func option(_ text: String) -> AnyCodable {
        if let number = Int(text) {
            return AnyCodable(number)
        }
        if let isOn = Bool(text) {
            return AnyCodable(isOn)
        }
        guard text.hasPrefix("["), text.hasSuffix("]") else {
            return AnyCodable(text)
        }
        return AnyCodable(text.dropFirst().dropLast().split(separator: ", ").map(String.init))
    }
}
