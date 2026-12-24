import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the options Rule Detail offers for a rule.
extension RuleStudioSteps {
    static func defineOptions(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("SwiftLint prints these options of {word}:") { @MainActor world, context in
            world.printedOptions[context.arguments[0].text] = try context.docString().content
        }
        try registry.define("Rule Detail offers these options of {word}:") { @MainActor world, context in
            let rule = context.arguments[0].text
            let options = try await world.requireOfferedOptions(of: rule)
            let shown = try world.shownOptions(of: rule)
            try checkRows(
                options.map { option in
                    [option.name, control(for: option), value(of: option, in: shown), value(of: option, in: .init())]
                },
                against: context.dataTable(),
                columns: ["option", "control", "value", "default"],
                what: "Rule Detail"
            )
        }
        try registry.define("Rule Detail offers no options of {word}") { @MainActor world, context in
            let options = try await world.requireOfferedOptions(of: context.arguments[0].text)
            try expectNoRows(options.map { [$0.name] }, what: "Rule Detail")
        }
    }

    /// Changes an option in `values` as Rule Detail's form does. An empty value is its button for the default.
    static func change(
        _ name: String,
        to text: String?,
        in values: inout RuleParameterValues,
        among options: [RuleParameter]
    ) throws {
        guard let option = options.first(where: { $0.name == name }) else {
            throw StepFailure("Rule Detail doesn't offer the option \(name).")
        }
        guard let text else {
            values.values[name] = nil
            return
        }
        if text == "none", RuleParameterValues.isErrorLevel(option, among: options) {
            values.setHasErrorLevel(false)
            return
        }
        let value: Any? = switch option.type {
        case .integer: Int(text)
        case .boolean: Bool(text)
        case .string: text
        case .array: list(text)
        }
        guard let value else {
            throw StepFailure("\(name) is a \(control(for: option)) in Rule Detail, which can't be \(text).")
        }
        values.setValue(value, for: option)
    }

    /// `[a, b]` as the texts in it, or nil for something else.
    static func list(_ text: String) -> [String]? {
        guard text.hasPrefix("["), text.hasSuffix("]") else { return nil }
        return text.dropFirst().dropLast().split(separator: ", ").map(String.init)
    }

    private static func control(for option: RuleParameter) -> String {
        switch option.type {
        case .integer: "number"
        case .boolean: "switch"
        case .string: "text"
        case .array: "list"
        }
    }

    private static func value(of option: RuleParameter, in values: RuleParameterValues) -> String {
        switch option.type {
        case .integer:
            // The pane knows an error level by the warning level beside it, which every rule with one has.
            return option.name == "error" && !values.hasErrorLevel ? "none" : String(values.intValue(for: option))

        case .boolean:
            return String(values.boolValue(for: option))

        case .string:
            let text = values.stringValue(for: option)
            return text.isEmpty ? "\"\"" : text

        case .array:
            return "[\(values.arrayValue(for: option).joined(separator: ", "))]"
        }
    }
}
