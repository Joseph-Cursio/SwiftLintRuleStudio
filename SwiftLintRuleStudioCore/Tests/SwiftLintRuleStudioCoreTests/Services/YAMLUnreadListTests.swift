//
//  YAMLUnreadListTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Lists SwiftLint ignores whole, because something in them isn't text. The app ignores them too,
//  and a save leaves them as they were.
//

@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct YAMLUnreadListTests {
    private typealias Engine = YAMLConfigurationEngine

    /// `yaml` saved after a change to a rule it doesn't mention, as an edit of the file or, with
    /// `keepingLayout` false, written anew.
    private func saved(_ yaml: String, keepingLayout: Bool) throws -> String {
        var config = try Engine.parse(yaml)
        config.rules["line_length"] = RuleConfiguration(enabled: true, parameters: ["warning": AnyCodable(130)])
        return try Engine.serialize(config, preservingLayoutOf: keepingLayout ? yaml : nil)
    }

    @Test("a list with a date, a number, a switch or an empty item in it is no list, and a save keeps it",
          arguments: ["2020-01-01", "2024", "1.5", "True", "~", ""], [true, false])
    func unreadListIsKept(item: String, keepingLayout: Bool) throws {
        let yaml = "excluded:\n  - Vendor\n  - \(item)\ndisabled_rules:\n  - todo\n  - \(item)\n"
        let config = try Engine.parse(yaml)
        #expect(config.excluded == nil)
        #expect(config.disabledRules == nil)

        let text = try saved(yaml, keepingLayout: keepingLayout)
        // An empty item may lose the space after its dash.
        let kept = item.isEmpty ? "  -" : "  - \(item)\n"
        #expect(text.contains("excluded:\n  - Vendor\n" + kept))
        #expect(text.contains("disabled_rules:\n  - todo\n" + kept))
        #expect(try Engine.parse(text).excluded == nil)
    }

    @Test("a list with a quoted date in it is read")
    func quotedDate() throws {
        #expect(try Engine.parse("excluded:\n  - Vendor\n  - '2020-01-01'\n").excluded == ["Vendor", "2020-01-01"])
    }

    @Test("a list with every entry commented out keeps its comments when something else is saved")
    func commentedOutList() throws {
        let yaml = "disabled_rules:\n  # - todo\nexcluded:\n  - Vendor\n"
        let text = try saved(yaml, keepingLayout: true)
        #expect(text.hasPrefix(yaml))
    }

    @Test("a rule turned off replaces a disabled_rules SwiftLint ignores")
    func replacedByNewList() throws {
        var config = try Engine.parse("disabled_rules:\n  - 2020-01-01\n")
        config.disabledRules = ["todo"]
        let text = try Engine.serialize(config)
        #expect(text == "disabled_rules:\n  - todo\n")
    }

    @Test("an opt_in_rules SwiftLint ignores still shadows enabled_rules, also once saved",
          arguments: ["opt_in_rules:\n", "opt_in_rules:\n  - 2020-01-01\n"])
    func shadowsEnabledRules(optIn: String) throws {
        let yaml = optIn + "enabled_rules:\n  - empty_count\n"
        #expect(RuleSwitches(try Engine.parse(yaml)).optIn.isEmpty)
        for keepingLayout in [true, false] {
            let config = try Engine.parse(try saved(yaml, keepingLayout: keepingLayout))
            #expect(config.optInRules == nil)
            #expect(RuleSwitches(config).optIn.isEmpty)
        }
    }

    @Test("an enabled_rules SwiftLint ignores keeps its name")
    func unreadEnabledRules() throws {
        let config = try Engine.parse("enabled_rules:\n  - empty_count\n  - 2020-01-01\n")
        #expect(config.optInRules == nil)
        #expect(RuleSwitches(config).optIn.isEmpty)
        let text = try Engine.serialize(config)
        #expect(text == "enabled_rules:\n  - empty_count\n  - 2020-01-01\n")
    }

    @Test("a reporter with no value is none, and isn't saved as one named ~")
    func nullReporter() throws {
        let config = try Engine.parse("reporter: ~\n")
        #expect(config.reporter == nil)
        #expect(try Engine.serialize(config) == "reporter: ~\n")
    }

    @Test("a lone empty path is kept as written, and doesn't stop a save", arguments: ["included", "excluded"])
    func emptyPath(key: String) throws {
        let config = try Engine.parse("\(key): ''\n")
        #expect(throws: Never.self) { try Engine.validated(config) }
        #expect(try Engine.serialize(config) == "\(key): ''\n")
    }

    @Test("a rule with a bare True or FALSE, which SwiftLint ignores, stays on and is kept as written",
          arguments: ["True", "FALSE"], [true, false])
    func capitalizedSwitchForRule(value: String, keepingLayout: Bool) throws {
        let yaml = "# why\nforce_cast: \(value)\nexcluded:\n  - Pods\n"
        #expect(try Engine.parse(yaml).rules["force_cast"] == nil)
        #expect(try saved(yaml, keepingLayout: keepingLayout).hasPrefix(yaml))
    }

    @Test("a value whose type comes from its tag keeps the type when Yams leaves the tag out",
          arguments: [
              ("!!int \"5\"", "5"), ("!!str 2020-01-01", "'2020-01-01'"), ("!!str 5", "'5'"), ("!hint ~", "'~'"),
          ])
    func taggedValues(written: String, rewritten: String) throws {
        let yaml = "cache_path: \(written)\nexcluded:\n  - \(written)\n  - 2024\n"
        #expect(try saved(yaml, keepingLayout: true).hasPrefix(yaml))
        #expect(try saved(yaml, keepingLayout: false).hasPrefix(
            "cache_path: \(rewritten)\nexcluded:\n  - \(rewritten)\n  - 2024\n"
        ))
    }

    @Test("folding a conflict leaves a list SwiftLint ignores, with its comment, where it is")
    func foldKeepsUnreadList() throws {
        let yaml = "only_rules:\n  - force_cast\n# about opt in\nopt_in_rules:\n  - 2020-01-01\n"
        let config = try Engine.parse(yaml + "disabled_rules:\n  - todo\n")
        #expect(try Engine.serialize(config.normalizedRuleLists()) == yaml)
    }
}
