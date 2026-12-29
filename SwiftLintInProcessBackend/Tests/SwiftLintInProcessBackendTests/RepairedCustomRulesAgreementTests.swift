//
//  RepairedCustomRulesAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  The custom rules that run once the app has repaired a file SwiftLint ignores, checked against the linked
//  SwiftLint (issues #191 and #361).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("The repair starts the custom rules the file lists but doesn't disable, by the linked SwiftLint")
struct RepairedCustomRulesAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe

    /// What `only_rules` has besides `colon`.
    nonisolated private static let listings = [
        ["custom_rules"], ["own_rule"], ["parent_rule"], ["own_rule", "custom_rules"], ["parent_rule", "custom_rules"],
    ]

    nonisolated private static let disabled = [
        ["todo"], ["own_rule"], ["other_rule"], ["child_rule"], ["parent_rule"], ["broken_rule"], ["custom_rules"],
        ["own_rule", "other_rule"], ["own_rule", "other_rule", "child_rule"], ["own_rule", "custom_rules"],
    ]

    /// Lists where `disabled_rules`, with `custom_rules` in it, covers all of `only_rules`.
    nonisolated private static let allDisabled: [(only: [String], disabled: [String])] = [
        (["own_rule", "custom_rules"], ["custom_rules", "other_rule"]),
        (["colon", "own_rule", "custom_rules"], ["colon", "custom_rules"]),
        (["own_rule", "other_rule"], ["custom_rules", "other_rule"]),
        (["parent_rule", "custom_rules"], ["custom_rules", "child_rule"]),
        (["child_rule", "custom_rules"], ["custom_rules", "second_child_rule"]),
    ]

    private static let customRules = Rule(
        id: "custom_rules", name: "Custom Rules", description: "", category: .style, isOptIn: false
    )

    /// The workspace's configs. Without `disabled`, SwiftLint accepts them as they are.
    private static func files(only: [String], disabled: [String]?) -> [String: String] {
        [
            "../team.yml": "custom_rules:\n  parent_rule: {regex: mark}\n",
            ".swiftlint.yml": "parent_config: ../team.yml\nchild_config: strict.yml\n"
                + "only_rules: [\((["colon"] + only).joined(separator: ", "))]\n"
                + (disabled.map { "disabled_rules: [\($0.joined(separator: ", "))]\n" } ?? "")
                + "custom_rules:\n  own_rule: {regex: mark}\n  other_rule: {regex: mark}\n"
                + "  broken_rule: {regex: '('}\n",
            "strict.yml": "custom_rules:\n  child_rule: {regex: mark}\n  second_child_rule: {regex: mark}\n",
        ]
    }

    private static func withWorkspace<T>(_ files: [String: String], _ body: (URL) throws -> T) throws -> T {
        let (repository, workspace) = try ResolvedConfigReferencedAgreementTests.makeWorkspace(
            .init(name: "", files: files, chain: [], runs: false)
        )
        defer { try? FileManager.default.removeItem(at: repository) }
        return try body(workspace)
    }

    @Test("What only_rules turns on runs after the repair, less what is disabled", arguments: listings, disabled)
    func repairAgrees(only: [String], disabled: [String]) throws {
        let listed = try Self.withWorkspace(Self.files(only: only, disabled: nil)) {
            try Probe.rulesAndCustomRules(for: "Sources/Probe.swift", in: $0).customRules
        }
        let expected = disabled.contains("custom_rules") ? [] : listed.subtracting(disabled)

        try Self.withWorkspace(Self.files(only: only, disabled: disabled)) { workspace in
            let file = workspace.appending(path: ".swiftlint.yml")
            let config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
            #expect(config.hasOnlyRulesConflict)
            try YAMLConfigurationEngine.save(config.normalizedRuleLists(), to: file, createBackup: false)

            let after = try Probe.rulesAndCustomRules(for: "Sources/Probe.swift", in: workspace)
            #expect(after.customRules == expected)
            #expect(after.rules.subtracting(["custom_rules"]) == ["colon"])

            let repaired = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
            #expect(repaired.ruleListSequence.customRulesThatRun == after.customRules)
            // SwiftLint warns about a name it doesn't know, and runs nothing for it.
            let named = Set(repaired.onlyRules ?? []).subtracting(["colon", "custom_rules"])
            #expect(named.isSubset(of: after.customRules))
            // The toggle reads the clashing file as the repair writes it.
            let isShownOn = RuleEnablementResolver.isRuleEnabled(Self.customRules, config: config)
            #expect(isShownOn == !after.customRules.isEmpty)
            // SwiftLint ran no custom rule while it ignored the file.
            let changes = ConfigChangeSummary(from: config, to: repaired, knownRules: [Self.customRules])
            #expect(Set(changes.turnedOn).intersection(repaired.customRuleIdsInReach) == after.customRules)
        }
    }

    /// The other lists always leave `colon`. Here nothing but custom rules listed by name can stay, as an empty
    /// `only_rules` would turn on every default rule.
    @Test("With nothing else left, custom rules listed by name run, unless disabled by name", arguments: allDisabled)
    func onlyNamedCustomRulesAreLeft(only: [String], disabled: [String]) throws {
        var files = Self.files(only: only, disabled: disabled)
        files[".swiftlint.yml"] = files[".swiftlint.yml"]?.replacing("[colon, ", with: "[", maxReplacements: 1)
        try Self.withWorkspace(files) { workspace in
            let file = workspace.appending(path: ".swiftlint.yml")
            let config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
            #expect(config.onlyRules == only)
            #expect(config.hasOnlyRulesConflict)
            try YAMLConfigurationEngine.save(config.normalizedRuleLists(), to: file, createBackup: false)

            let after = try Probe.rulesAndCustomRules(for: "Sources/Probe.swift", in: workspace)
            #expect(after.customRules == Set(only).subtracting(disabled))
            #expect(after.rules.subtracting(["custom_rules"]).isEmpty)
        }
    }

    /// The repair reads the clashing lists the same way. In a `child_config`, `custom_rules` in `disabled_rules`
    /// leaves those running that an `only_rules` before it lists by name.
    @Test("In one file, disabling custom_rules turns off a custom rule that another list names")
    func disablingCustomRules() throws {
        let yaml = "opt_in_rules: [own_rule]\ndisabled_rules: [custom_rules]\n"
            + "custom_rules:\n  own_rule: {regex: mark}\n"
        try Self.withWorkspace([".swiftlint.yml": yaml]) { workspace in
            let running = try Probe.rulesAndCustomRules(for: "Sources/Probe.swift", in: workspace)
            #expect(running.customRules.isEmpty)
        }
    }
}
