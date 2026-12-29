//
//  CustomRulesRepairTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The repair of a file SwiftLint ignores, where only_rules lists custom_rules and disabled_rules names some of the
//  rules it stands for (issue #191), or custom_rules itself beside them (issue #361).
//  RepairedCustomRulesAgreementTests checks the same against SwiftLint.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct CustomRulesRepairTests {
    private typealias Config = YAMLConfigurationEngine.YAMLConfig

    private static let printAndDump = "custom_rules:\n  no_print: {regex: print}\n  no_dump: {regex: dump}\n"

    /// Calls `body` with the `.swiftlint.yml` of a project holding `files`, by their paths from its folder.
    private static func withProject<T>(_ files: [String: String], _ body: (URL) throws -> T) throws -> T {
        let folder = try TestTempDirectory.make("custom-rules-repair")
        defer { try? FileManager.default.removeItem(at: folder) }
        for (path, text) in files {
            try text.write(to: folder.appendingPathComponent(path), atomically: true, encoding: .utf8)
        }
        return try body(folder.appendingPathComponent(".swiftlint.yml"))
    }

    private static func repaired(_ files: [String: String]) throws -> Config {
        try withProject(files) { try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: $0) }.normalizedRuleLists()
    }

    private static func repaired(_ yaml: String) throws -> Config {
        try YAMLConfigurationEngine.parse(yaml).normalizedRuleLists()
    }

    // MARK: - One file

    @Test("the names of the others replace custom_rules, at the end, when one of them is disabled", arguments: [
        ("only_rules: [force_cast, custom_rules]\ndisabled_rules: [no_print]\n", ["force_cast", "no_dump"]),
        ("only_rules: [custom_rules, force_cast]\ndisabled_rules: [no_print]\n", ["force_cast", "no_dump"]),
        ("only_rules: [custom_rules, no_print]\ndisabled_rules: [no_print]\n", ["no_dump"]),
        ("only_rules: [no_dump, custom_rules]\ndisabled_rules: [no_print]\n", ["no_dump"]),
        ("only_rules: [force_cast]\nopt_in_rules: [custom_rules]\ndisabled_rules: [no_dump]\n",
         ["force_cast", "no_print"]),
        ("only_rules: [force_cast, custom_rules]\ndisabled_rules: [no_print, no_dump]\n", ["force_cast"]),
    ])
    func othersAreNamed(lists: String, expected: [String]) throws {
        let repaired = try Self.repaired(lists + Self.printAndDump)
        #expect(repaired.onlyRules == expected)
        #expect(!repaired.hasOnlyRulesConflict)
        #expect(repaired.normalizedRuleLists() == repaired)
    }

    @Test("custom_rules stays when no custom rule is disabled", arguments: [
        "only_rules: [force_cast, custom_rules]\ndisabled_rules: [todo]\n",
        "only_rules: [force_cast]\nopt_in_rules: [custom_rules]\n",
    ])
    func customRulesStays(lists: String) throws {
        #expect(try Self.repaired(lists + Self.printAndDump).onlyRules == ["force_cast", "custom_rules"])
    }

    @Test("disabling custom_rules turns off those listed by name too")
    func disablingCustomRulesTurnsOffAll() throws {
        let repaired = try Self.repaired(
            "only_rules: [force_cast, no_print]\nopt_in_rules: [custom_rules]\ndisabled_rules: [custom_rules]\n"
                + "analyzer_rules: [no_dump, unused_import]\n" + Self.printAndDump
        )
        #expect(repaired.onlyRules == ["force_cast"])
        #expect(repaired.analyzerRules == ["unused_import"])
    }

    /// The first is the example of issue #361. To keep the whole list would start `no_dump`, which the file disables.
    @Test("custom rules listed by name stay rather than empty only_rules, less those disabled by name", arguments: [
        ("only_rules: [no_print, custom_rules]\ndisabled_rules: [custom_rules, no_dump]\n", ["no_print"]),
        ("only_rules: [colon, no_print, custom_rules]\ndisabled_rules: [colon, custom_rules]\n", ["no_print"]),
        ("only_rules: [no_print, no_dump]\ndisabled_rules: [custom_rules, no_dump]\n", ["no_print"]),
        ("only_rules: [custom_rules]\nopt_in_rules: [no_print]\ndisabled_rules: [custom_rules]\n", ["no_print"]),
        ("only_rules: [no_print]\nopt_in_rules: [no_dump]\ndisabled_rules: [custom_rules]\n", ["no_print"]),
        ("only_rules: [custom_rules, no_print]\nanalyzer_rules: [no_dump]\ndisabled_rules: [custom_rules]\n",
         ["no_print"]),
    ])
    func listedByNameStay(lists: String, expected: [String]) throws {
        let repaired = try Self.repaired(lists + Self.printAndDump + "  no_exit: {regex: exit}\n")
        #expect(repaired.onlyRules == expected)
        #expect(repaired.analyzerRules == nil)
        #expect(repaired.ruleListSequence.customRulesThatRun == ["no_print"])
        #expect(repaired.normalizedRuleLists() == repaired)
    }

    /// Every way to list a standard rule, two custom rules and `custom_rules`.
    @Test("the repair leaves on no rule that disabled_rules names, unless it names every rule listed")
    func noRuleDisabledByNameStaysOn() throws {
        let ids = ["force_cast", "no_print", "no_dump", "custom_rules"]
        let subsets = (0 ..< 1 << ids.count).map { bits in
            ids.indices.filter { bits & 1 << $0 != 0 }.map { ids[$0] }
        }
        let start = try YAMLConfigurationEngine.parse(Self.printAndDump)
        for only in subsets where !only.isEmpty {
            for disabled in subsets where !disabled.isEmpty {
                for optIn in [[], ["no_print"], ["custom_rules"]] {
                    var config = start
                    config.onlyRules = only
                    config.optInRules = optIn.isEmpty ? nil : optIn
                    config.disabledRules = disabled
                    let asked = (only + optIn).filter { !disabled.contains($0) }
                        .flatMap { $0 == "custom_rules" ? ["no_print", "no_dump"] : [$0] }
                    guard !asked.allSatisfy(disabled.contains) else { continue }

                    let repaired = config.normalizedRuleLists()
                    let running = repaired.ruleListSequence.customRulesThatRun.union(repaired.onlyRules ?? [])
                    #expect(running.isDisjoint(with: disabled), "\(only) + \(optIn) - \(disabled)")
                }
            }
        }
    }

    @Test("the comments in only_rules stay when names replace custom_rules in the middle of it")
    func commentsStay() throws {
        let yaml = """
        only_rules:
          # Agreed in May
          - force_cast
          - custom_rules
          # Crashes in production
          - force_try # for now
        disabled_rules:
          - no_print
        custom_rules:
          no_print:
            regex: "print"
          no_dump:
            regex: "dump"

        """
        let repaired = try YAMLConfigurationEngine.serialize(Self.repaired(yaml), preservingLayoutOf: yaml)
        #expect(repaired == """
        only_rules:
          # Agreed in May
          - force_cast
          # Crashes in production
          - force_try # for now
          - no_dump
        custom_rules:
          no_print:
            regex: "print"
          no_dump:
            regex: "dump"

        """)
    }

    @Test("custom_rules in analyzer_rules, which SwiftLint reads with only_rules, is replaced too")
    func analyzerRules() throws {
        let one = try Self.repaired(
            "only_rules: [force_cast]\nanalyzer_rules: [custom_rules]\ndisabled_rules: [no_print]\n" + Self.printAndDump
        )
        #expect(one.onlyRules == ["force_cast"])
        #expect(one.analyzerRules == ["no_dump"])

        let both = try Self.repaired(
            "only_rules: [force_cast, custom_rules]\nanalyzer_rules: [custom_rules]\ndisabled_rules: [no_print]\n"
                + Self.printAndDump
        )
        #expect(both.onlyRules == ["force_cast"])
        #expect(both.analyzerRules == ["no_dump"])
    }

    @Test("only_rules stays as it was when every rule in it is disabled, custom rules included", arguments: [
        ("[force_cast, custom_rules]", "[force_cast, no_print, no_dump]", ["force_cast", "custom_rules"]),
        ("[custom_rules]", "[no_print, no_dump]", ["custom_rules"]),
        ("[no_print]", "[custom_rules]", ["no_print"]),
        ("[no_print, custom_rules]", "[no_print, no_dump, custom_rules]", ["no_print", "custom_rules"]),
    ])
    func everyRuleDisabled(only: String, disabled: String, expected: [String]) throws {
        let repaired = try Self.repaired("only_rules: \(only)\ndisabled_rules: \(disabled)\n" + Self.printAndDump)
        #expect(repaired.onlyRules == expected)
        #expect(repaired.disabledRules == nil)
    }

    @Test("a custom rule whose settings SwiftLint rejects isn't named, and one that is disabled stays off once fixed")
    func rejectedCustomRules() throws {
        func repaired(disabled: String) throws -> [String]? {
            try Self.repaired(
                "only_rules: [force_cast, custom_rules]\ndisabled_rules: [\(disabled)]\n"
                    + Self.printAndDump + "  broken: {regex: '('}\n"
            ).onlyRules
        }
        #expect(try repaired(disabled: "no_print") == ["force_cast", "no_dump"])
        #expect(try repaired(disabled: "broken") == ["force_cast", "no_dump", "no_print"])
    }

    // MARK: - Linked configs

    @Test("a child_config's custom rules count, since custom_rules stands for them as well")
    func childConfig() throws {
        let child = "custom_rules:\n  no_exit: {regex: exit}\n  no_abort: {regex: abort}\n"
        let own = "child_config: child.yml\nonly_rules: [force_cast, custom_rules]\n"
        let ofChild = try Self.repaired([".swiftlint.yml": own + "disabled_rules: [no_exit]\n", "child.yml": child])
        #expect(ofChild.onlyRules == ["force_cast", "no_abort"])
        let ofFile = try Self.repaired([
            ".swiftlint.yml": own + "disabled_rules: [no_print]\n" + Self.printAndDump, "child.yml": child,
        ])
        #expect(ofFile.onlyRules == ["force_cast", "no_abort", "no_dump", "no_exit"])
    }

    /// Naming them would start them.
    @Test("a parent_config's custom rules aren't named, since custom_rules doesn't stand for them")
    func parentConfig() throws {
        func repaired(disabled: String) throws -> [String]? {
            try Self.repaired([
                ".swiftlint.yml": "parent_config: parent.yml\nonly_rules: [force_cast, custom_rules]\n"
                    + "disabled_rules: [\(disabled)]\n" + Self.printAndDump,
                "parent.yml": "custom_rules:\n  no_exit: {regex: exit}\n  no_abort: {regex: abort}\n",
            ]).onlyRules
        }
        #expect(try repaired(disabled: "no_print") == ["force_cast", "no_dump"])
        #expect(try repaired(disabled: "no_exit") == ["force_cast", "custom_rules"])
    }

    @Test("a parent_config's custom rule listed by name leaves when it, or custom_rules, is disabled", arguments: [
        "no_exit", "custom_rules",
    ])
    func parentConfigByName(disabled: String) throws {
        let repaired = try Self.repaired([
            ".swiftlint.yml": "parent_config: parent.yml\nonly_rules: [force_cast, no_exit]\n"
                + "disabled_rules: [\(disabled)]\n",
            "parent.yml": "custom_rules:\n  no_exit: {regex: exit}\n",
        ])
        #expect(repaired.onlyRules == ["force_cast"])
    }

    /// SwiftLint checks the names in `only_rules` when it merges the next config, and warns about any not defined yet.
    @Test("a custom rule of the child_config's own child_config isn't named, since SwiftLint would reject the name")
    func grandchildConfig() throws {
        let repaired = try Self.repaired([
            ".swiftlint.yml": "child_config: child.yml\nonly_rules: [force_cast, custom_rules]\n"
                + "disabled_rules: [no_print]\n" + Self.printAndDump,
            "child.yml": "child_config: grandchild.yml\ncustom_rules:\n  no_exit: {regex: exit}\n",
            "grandchild.yml": "custom_rules:\n  no_abort: {regex: abort}\n",
        ])
        #expect(repaired.onlyRules == ["force_cast", "no_dump", "no_exit"])
    }

    @Test("a linked config that can't be read counts for nothing")
    func unreadableConfig() throws {
        func repaired(disabled: String) throws -> [String]? {
            try Self.repaired([
                ".swiftlint.yml": "child_config: https://example.com/team.yml\n"
                    + "only_rules: [force_cast, custom_rules]\ndisabled_rules: [\(disabled)]\n" + Self.printAndDump,
            ]).onlyRules
        }
        #expect(try repaired(disabled: "no_exit") == ["force_cast", "custom_rules"])
        #expect(try repaired(disabled: "no_print") == ["force_cast", "no_dump"])
    }

    /// Once the child is put right too, `custom_rules` would start `no_exit`.
    @Test("a disabled custom rule of a linked config SwiftLint can't use stays off")
    func unusedConfig() throws {
        let repaired = try Self.repaired([
            ".swiftlint.yml": "child_config: child.yml\nonly_rules: [force_cast, custom_rules]\n"
                + "disabled_rules: [no_exit]\n" + Self.printAndDump,
            "child.yml": "only_rules: [todo]\ndisabled_rules: [todo]\ncustom_rules:\n  no_exit: {regex: exit}\n",
        ])
        #expect(repaired.onlyRules == ["force_cast", "no_dump", "no_print"])
    }

    // MARK: - What goes by the repair

    @Test("Rule Audit's copy of the file is the repaired one")
    func ruleAudit() throws {
        let yaml = "only_rules: [force_cast, custom_rules]\ndisabled_rules: [no_print]\n" + Self.printAndDump
        let mirrored = try Self.withProject([".swiftlint.yml": yaml]) { file in
            let workspace = Workspace(path: file.deletingLastPathComponent())
            let shadow = try SimulationWorkspaceBuilder().makeWorkspace(for: workspace, baseConfigPath: nil)
            defer { shadow.cleanup() }
            try shadow.applyRule("todo", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)
            return try YAMLConfigurationEngine.loadConfig(at: shadow.root.appendingPathComponent(".swiftlint.yml"))
        }
        #expect(mirrored.onlyRules == ["force_cast", "no_dump", "todo"])
    }

    @Test("the custom_rules toggle is off when the repair leaves none running")
    func toggle() throws {
        let customRules = Rule(id: "custom_rules", name: "", description: "", category: .style, isOptIn: false)
        func isOn(disabled: String) throws -> Bool {
            let yaml = "only_rules: [force_cast, custom_rules]\ndisabled_rules: \(disabled)\n" + Self.printAndDump
            return try RuleEnablementResolver.isRuleEnabled(customRules, config: YAMLConfigurationEngine.parse(yaml))
        }
        #expect(try isOn(disabled: "[no_print]"))
        #expect(try !isOn(disabled: "[no_print, no_dump]"))
    }
}
