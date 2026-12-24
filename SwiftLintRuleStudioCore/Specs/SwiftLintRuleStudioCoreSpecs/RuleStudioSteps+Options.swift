import Foundation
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
        try registry.define("Rule Detail says that {word} has the settings of {word}") { @MainActor world, context in
            let name = context.arguments[0].text
            let source = try world.sourceOfSettings(of: context.arguments[1].text)
            try expect(
                source == .parentConfig(name) || source == .childConfig(name),
                "Rule Detail \(source.map { "says that they come from \($0.name)" } ?? "says nothing of the kind")."
            )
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
        case .array: nil
        }
        if let value {
            values.setValue(value, for: option)
        } else if option.type != .array || !change(option, to: list(text), in: &values) {
            throw StepFailure("\(name) is a \(control(for: option)) in Rule Detail, which can't be \(text).")
        }
    }

    /// Changes a list as the form does: takes out the entries that `texts` doesn't have, one by one, then adds the rest
    /// at the end. Returns whether the list then shows `texts`.
    private static func change(
        _ option: RuleParameter,
        to texts: [String]?,
        in values: inout RuleParameterValues
    ) -> Bool {
        guard let texts else { return false }
        var added = texts[...]
        var removed: [Int] = []
        for (index, entry) in values.arrayValue(for: option).enumerated() {
            if entry == added.first {
                added.removeFirst()
            } else {
                removed.append(index)
            }
        }
        for index in removed.reversed() {
            values.removeEntry(at: index, from: option)
        }
        for text in added {
            values.addEntry(text, to: option)
        }
        return values.arrayValue(for: option) == texts
    }

    /// `[a, b]` as the texts in it, or nil for something else. An entry can be a list or a
    /// block too: `[[a, b], [c]]`.
    static func list(_ text: String) -> [String]? {
        guard text.hasPrefix("["), text.hasSuffix("]") else { return nil }
        var depth = 0
        let entries = text.dropFirst().dropLast().split { character in
            depth += "[{".contains(character) ? 1 : "]}".contains(character) ? -1 : 0
            return depth == 0 && character == ","
        }
        return entries.map { $0.trimmingCharacters(in: .whitespaces) }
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
