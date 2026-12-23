//
//  CustomRulesToggleTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What turning `custom_rules` on or off writes beneath an `only_rules`, where SwiftLint goes by each custom
//  rule's own name (issue #221). That it agrees with SwiftLint is checked in the backend package, in
//  CustomRulesAgreementTests, and the common cases are in toggling_rules.feature.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct CustomRulesToggleTests {
    private static let customRules = Rule(
        id: "custom_rules", name: "Custom Rules", description: "", category: .style, isOptIn: false
    )
    private static let twoRules = "custom_rules:\n  no_print: {regex: print}\n  no_dump: {regex: dump}\n"

    /// A file with nothing in it but the names of its `parents`, the furthest first, and its `child`.
    private static func config(parents: String..., child: String = "") throws -> YAMLConfigurationEngine.YAMLConfig {
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("CustomRulesToggleTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        for (index, parent) in parents.enumerated() {
            let above = index == 0 ? "" : "parent_config: parent\(index - 1).yml\n"
            try (above + parent)
                .write(to: workspace.appendingPathComponent("parent\(index).yml"), atomically: true, encoding: .utf8)
        }
        try child.write(to: workspace.appendingPathComponent("child.yml"), atomically: true, encoding: .utf8)
        let file = workspace.appendingPathComponent(".swiftlint.yml")
        try "parent_config: parent\(parents.count - 1).yml\nchild_config: child.yml\n"
            .write(to: file, atomically: true, encoding: .utf8)
        return try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
    }

    @Test("A setting for all the custom rules isn't one of them, nor is one named like a deprecated alias")
    func notCustomRules() throws {
        var config = try YAMLConfigurationEngine.parse(
            "only_rules: [force_cast, custom_rules, variable_name]\ncustom_rules:\n"
                + "  default_execution_mode: sourcekit\n  variable_name: {regex: print}\n"
        )
        #expect(config.customRuleIds == ["variable_name"])
        try config.turnOffRules(["custom_rules"]) { _ in .standard }
        // SwiftLint takes the name for identifier_name in a list.
        #expect(config.onlyRules == ["force_cast", "variable_name"])
    }

    @Test("A custom rule no list can name isn't written: one without a regex, or one called all")
    func unnameable() throws {
        var config = try Self.config(
            parents: "only_rules: [force_cast, broken]\ncustom_rules:\n  broken: {name: No regex}\n"
                + "  all: {regex: print}\n  no_print: {regex: print}\n"
        )
        #expect(!RuleEnablementResolver.isRuleEnabled(Self.customRules, config: config))
        config.turnOnRule("custom_rules", kind: .standard)
        #expect(config.optInRules == ["custom_rules", "no_print"])
        #expect(RuleEnablementResolver.isRuleEnabled(Self.customRules, config: config))
    }

    @Test("A custom rule's regex counts when a YAML merge key brings it in")
    func mergedRegex() throws {
        let config = try YAMLConfigurationEngine.parse(
            "shared: &shared {regex: print}\ncustom_rules:\n  no_print: {<<: *shared, name: No print}\n"
        )
        #expect(config.usableCustomRuleIds == ["no_print"])
    }

    @Test("A custom rule whose settings hold a variable is one SwiftLint can use, as the workspace's path is in it")
    func workingDirectory() throws {
        let config = try YAMLConfigurationEngine.parse(
            "custom_rules:\n  no_print: {regex: print, included: '${PWD}/Sources/.*'}\n"
                + "  no_dump: {regex: dump, included: '${NO_SUCH_VARIABLE}/.*'}\n"
        )
        #expect(config.usableCustomRuleIds == ["no_print"])
    }

    @Test("Turning custom_rules on leaves out a custom rule SwiftLint rejects, until its settings are put right")
    func rejected() throws {
        let parent = "only_rules: [force_cast]\ncustom_rules:\n  no_print: {regex: print}\n"
        var before = try Self.config(parents: parent + "  no_dump: {regex: dump, severity: high}\n")
        before.turnOnRule("custom_rules", kind: .standard)
        #expect(before.optInRules == ["custom_rules", "no_print"])

        let listed = parent.replacingOccurrences(of: "cast]", with: "cast, no_dump, no_print]")
        let broken = try Self.config(parents: listed + "  no_dump: {regex: dump, severity: high}\n")
        let mended = try Self.config(parents: listed + "  no_dump: {regex: dump, severity: error}\n")
        let noDump = ConfigChangeSummary(turnedOn: ["no_dump"], customRules: ["no_dump"])
        #expect(ConfigChangeSummary(from: broken, to: mended) == noDump)
    }

    @Test("Turning custom_rules off takes a custom rule SwiftLint rejects off the list too, so it can't start later")
    func rejectedAndTurnedOff() throws {
        let rules = "custom_rules:\n  no_print: {regex: print}\n  no_dump: {regex: dump, severity: high}\n"
        var config = try YAMLConfigurationEngine.parse("only_rules: [force_cast, no_print, no_dump]\n" + rules)
        try config.turnOffRules(["custom_rules"]) { _ in .standard }
        #expect(config.onlyRules == ["force_cast"])

        var others = try YAMLConfigurationEngine.parse("only_rules: [no_print, no_dump]\n" + rules)
        #expect(throws: YAMLConfigError.self) { try others.turnOffRules(["custom_rules"]) { _ in .standard } }
    }

    @Test("Turning custom_rules on again takes back the name of a custom rule SwiftLint has come to reject")
    func rejectedSinceTurnedOff() throws {
        let parent = "only_rules: [force_cast, custom_rules]\ncustom_rules:\n  no_print: {regex: print}\n"
        var config = try Self.config(parents: parent + "  no_dump: {regex: dump, severity: high}\n")
        config.disabledRules = ["custom_rules", "no_dump", "no_print"]
        config.turnOnRule("custom_rules", kind: .standard)
        #expect(config.disabledRules == nil)
        #expect(config.ruleListSequence.customRulesThatRun == ["no_print"])
    }

    @Test("The change summary counts the custom rules that run, not custom_rules or one SwiftLint rejects", arguments: [
        ("force_cast, custom_rules", 2), ("force_cast, no_dump", 1), ("force_cast, no_print, no_dump, custom_rules", 2),
    ])
    func countInSummary(listed: String, count: Int) throws {
        let after = try YAMLConfigurationEngine.parse(
            "only_rules: [\(listed)]\ncustom_rules:\n  no_print: {regex: print}\n  no_dump: {message: No regex}\n"
        )
        let changes = ConfigChangeSummary(from: .init(), to: after)
        let rules = count == 1 ? "1 rule" : "\(count) rules"
        #expect(changes.otherChanges.contains("only_rules added: only the \(rules) it lists run now"))
    }

    @Test("Turning custom_rules on leaves off the custom rules a parent config turns off by name", arguments: [
        ("disabled_rules: [custom_rules, no_dump]\n", ["custom_rules"]),
        ("only_rules: [force_cast]\n", ["custom_rules", "no_dump", "no_print"]),
    ])
    func parentsDisabledRules(parent: String, listed: [String]) throws {
        var config = try Self.config(parents: parent + Self.twoRules)
        config.turnOnRule("custom_rules", kind: .standard)
        #expect(config.optInRules == listed)
    }

    @Test("Beneath a grandparent's only_rules too")
    func parentsDisabledRulesBeneathOnlyRules() throws {
        var config = try Self.config(
            parents: "only_rules: [force_cast]\n" + Self.twoRules, "disabled_rules: [no_dump]\n"
        )
        config.turnOnRule("custom_rules", kind: .standard)
        #expect(config.optInRules == ["custom_rules", "no_print"])
    }

    @Test("A child config that turns off one custom rule doesn't keep another from starting")
    func childTurnsOffOne() throws {
        var config = try Self.config(
            parents: "only_rules: [force_cast, no_print]\n" + Self.twoRules, child: "disabled_rules: [no_print]\n"
        )
        #expect(!RuleEnablementResolver.isRuleEnabled(Self.customRules, config: config))
        #expect(throws: Never.self) { try config.checkLinkedConfigs(allow: [Self.customRules], enabled: true) }
        config.turnOnRule("custom_rules", kind: .standard)
        #expect(config.ruleListSequence.customRulesThatRun == ["no_dump"])
    }

    @Test("Turning custom_rules off is refused when only_rules names nothing but custom rules")
    func wouldEmptyOnlyRules() throws {
        let before = try YAMLConfigurationEngine.parse("only_rules: [no_print, custom_rules]\n" + Self.twoRules)
        var config = before
        #expect(throws: YAMLConfigError.self) {
            try config.turnOffRules(["custom_rules"]) { _ in .standard }
        }
        #expect(config == before)
    }

    @Test("Turned off together with another rule, the custom rules leave only_rules with it")
    func together() throws {
        var config = try YAMLConfigurationEngine.parse(
            "only_rules: [no_print, force_cast, custom_rules, todo]\n" + Self.twoRules
        )
        try config.turnOffRules(["custom_rules", "todo"]) { _ in .standard }
        #expect(config.onlyRules == ["force_cast"])
        #expect(config.disabledRules == nil)
    }

    @Test("Without only_rules, custom_rules alone is written")
    func defaultMode() throws {
        var config = try YAMLConfigurationEngine.parse("disabled_rules: [no_dump]\n" + Self.twoRules)
        try config.turnOffRules(["custom_rules"]) { _ in .standard }
        #expect(config.disabledRules == ["no_dump", "custom_rules"])
        config.turnOnRule("custom_rules", kind: .standard)
        #expect(config.disabledRules == ["no_dump"])
        #expect(config.optInRules == nil)
    }

    @Test("A custom rule that only one side's parent config defines is a difference between the two")
    func definedByOneParent() throws {
        let team = "only_rules: [force_cast, custom_rules]\ncustom_rules:\n  no_print: {regex: print}\n"
        let before = try Self.config(parents: team)
        let after = try Self.config(parents: team + "  no_dump: {regex: dump}\n")
        let noDump = ConfigChangeSummary(turnedOn: ["no_dump"], customRules: ["no_dump"])
        #expect(ConfigChangeSummary(from: before, to: after) == noDump)
    }
}
