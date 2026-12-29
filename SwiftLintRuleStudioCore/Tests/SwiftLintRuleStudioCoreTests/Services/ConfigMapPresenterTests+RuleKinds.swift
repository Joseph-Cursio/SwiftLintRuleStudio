//
//  ConfigMapPresenterTests+RuleKinds.swift
//  SwiftLintRuleStudioCoreTests
//
//  What the Config Map says where it takes a rule's kind to know (#255): `all` in a list, and settings for a rule
//  that has to be opted in.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

extension ConfigMapPresenterTests {
    private static let ruleKinds = RuleKinds([
        rule("empty_count", isOptIn: true),
        rule("explicit_init", isOptIn: true),
        rule("unused_import", isOptIn: true, isAnalyzer: true),
        rule("force_cast"),
        rule("todo"),
    ])

    private static func rule(_ identifier: String, isOptIn: Bool = false, isAnalyzer: Bool = false) -> Rule {
        Rule(
            id: identifier,
            name: identifier,
            description: "",
            category: .lint,
            isOptIn: isOptIn,
            isAnalyzer: isAnalyzer
        )
    }

    /// What the map shows for `Sub`, each rule as `rule: state, set by`.
    @MainActor
    private func mapOfSub(
        root rootYAML: String,
        sub subYAML: String,
        ruleKinds: RuleKinds
    ) throws -> (rows: [String], display: ResolvedConfigDisplay) {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(rootYAML, at: "", in: root)
        try writeConfig(subYAML, at: "Sub", in: root)
        let configTree = tree(in: root)
        let resolved = ResolvedConfigurationEngine().resolve(
            at: root.appendingPathComponent("Sub", isDirectory: true),
            in: configTree,
            ruleKinds: ruleKinds
        )
        let display = ConfigMapPresenter().display(for: resolved, in: configTree)
        return (display.ruleRows.map { "\($0.id): \($0.state), \($0.setBy)" }, display)
    }

    @Test("all in opt_in_rules turns on each opt-in rule, except those the same config disables")
    @MainActor
    func testAllOptInRules() throws {
        let map = try mapOfSub(
            root: "disabled_rules: [empty_count, unused_import]\n",
            sub: "opt_in_rules: [all]\ndisabled_rules: [explicit_init]\n",
            ruleKinds: Self.ruleKinds
        )
        #expect(map.rows == [
            "empty_count: on (opt-in), Sub",
            "explicit_init: off (disabled), Sub",
            "unused_import: off (disabled), root",
        ])
        #expect(map.display.unknownRulesNotice == nil)
    }

    @Test("all in analyzer_rules takes the place of the other rules there")
    @MainActor
    func testAllAnalyzerRules() throws {
        let map = try mapOfSub(
            root: "disabled_rules: [empty_count, unused_import]\n",
            sub: "analyzer_rules: [all, empty_count]\n",
            ruleKinds: Self.ruleKinds
        )
        #expect(map.rows == ["empty_count: off (disabled), root", "unused_import: analyzer, Sub"])
    }

    @Test("a config beneath one with all can turn a rule off again")
    @MainActor
    func testDisablingOneOfAll() throws {
        let map = try mapOfSub(
            root: "opt_in_rules: [all]\n",
            sub: "disabled_rules: [empty_count]\n",
            ruleKinds: Self.ruleKinds
        )
        #expect(map.rows == ["empty_count: off (disabled), Sub", "explicit_init: on (opt-in), root"])
    }

    @Test("a rule the installed SwiftLint has under its old name is one rule, under its current name")
    @MainActor
    func testRuleUnderItsOldName() throws {
        let map = try mapOfSub(
            root: "opt_in_rules: [all]\n",
            sub: "disabled_rules: [if_let_shadowing]\n",
            ruleKinds: RuleKinds([Self.rule("if_let_shadowing", isOptIn: true)])
        )
        #expect(map.rows == ["shorthand_optional_binding: off (disabled), Sub"])
    }

    @Test("all names no rule in disabled_rules or only_rules, nor in analyzer_rules beside only_rules")
    @MainActor
    func testAllElsewhereNamesNothing() throws {
        let disabled = try mapOfSub(root: "strict: true\n", sub: "disabled_rules: [all]\n", ruleKinds: Self.ruleKinds)
        #expect(disabled.rows.isEmpty)

        let only = try mapOfSub(
            root: "opt_in_rules: [all]\n",
            sub: "only_rules: [all, todo]\nanalyzer_rules: [all]\n",
            ruleKinds: Self.ruleKinds
        )
        #expect(only.rows == ["todo: on (only_rules), Sub"])
        #expect(only.display.onlyRulesNotice?.hasPrefix("Only 1 rule ") == true)
    }

    @Test("settings for a rule nothing opts in show it as off, with where they come from")
    @MainActor
    func testSettingsDoNotTurnARuleOn() throws {
        let map = try mapOfSub(
            root: "empty_count: error\nunused_import:\n  severity: error\nforce_cast: warning\n",
            sub: "empty_count: warning\n",
            ruleKinds: Self.ruleKinds
        )
        #expect(map.rows == [
            "empty_count: off (not opted in), Sub",
            "force_cast: warning, root",
            "unused_import: off (not opted in), root",
        ])
        #expect(map.display.ruleRows.first?.detail == "overrides root")
    }

    @Test("without SwiftLint's rules the map says it may be wrong, only where they matter", arguments: [
        (root: "disabled_rules: [empty_count]\n", sub: "opt_in_rules: [all]\n", matters: true),
        (root: "disabled_rules: [unused_import]\n", sub: "analyzer_rules: [all]\n", matters: true),
        (root: "empty_count: error\n", sub: "strict: true\n", matters: true),
        (root: "empty_count: error\n", sub: "opt_in_rules: [empty_count]\n", matters: false),
        (root: "only_rules: [todo]\nempty_count: error\n", sub: "strict: true\n", matters: false),
        (root: "only_rules: [todo]\n", sub: "opt_in_rules: [all]\n", matters: true),
        (root: "opt_in_rules: [all]\n", sub: "only_rules: [todo]\n", matters: false),
    ])
    @MainActor
    func testUnknownRulesNotice(root: String, sub: String, matters: Bool) throws {
        let unknown = try mapOfSub(root: root, sub: sub, ruleKinds: .unknown)
        #expect((unknown.display.unknownRulesNotice != nil) == matters)
        #expect(!unknown.display.ruleRows.contains { $0.id == "all" })

        let known = try mapOfSub(root: root, sub: sub, ruleKinds: Self.ruleKinds)
        #expect(known.display.unknownRulesNotice == nil)
    }

    @Test("a folder's badge says all, and doesn't count it as a rule", arguments: [
        ("opt_in_rules: [all]\n", "+all opt-in"),
        ("opt_in_rules: [all, empty_count]\nanalyzer_rules: [all]\n", "+all opt-in, all analyzer"),
        ("disabled_rules: [all]\n", "no rule changes"),
        ("disabled_rules: [all, todo]\n", "-1 disabled"),
        ("only_rules: [all, todo]\n", "only 1 rule"),
    ])
    @MainActor
    func testBadgeForAll(yaml: String, badge: String) throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(yaml, at: "", in: root)
        #expect(ConfigMapPresenter().treeRows(for: tree(in: root)).first?.badge == badge)
    }

    /// SwiftLint adds `analyzer_rules` to `only_rules` in the same file (issue #269).
    @Test("the only-rules badge counts the file's analyzer_rules, as the notice does", arguments: [
        ("only_rules: [force_cast]\nanalyzer_rules: [unused_import]\n", "only 2 rules"),
        ("only_rules: [force_cast, unused_import]\nanalyzer_rules: [unused_import]\n", "only 2 rules"),
        ("only_rules: [shorthand_optional_binding]\nanalyzer_rules: [if_let_shadowing]\n", "only 1 rule"),
        ("only_rules: [force_cast]\nanalyzer_rules: [all]\n", "only 1 rule"),
        ("only_rules: [force_cast]\nanalyzer_rules: [custom_rules]\n" + twoCustomRules, "only 3 rules"),
        ("only_rules: [force_cast]\nanalyzer_rules: [no_print]\n" + twoCustomRules, "only 2 rules"),
        ("only_rules: []\nanalyzer_rules: [unused_import]\n", "1 analyzer"),
    ])
    @MainActor
    func testOnlyRulesBadgeCountsAnalyzerRules(yaml: String, badge: String) throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(yaml, at: "", in: root)

        let configTree = tree(in: root)
        #expect(ConfigMapPresenter().treeRows(for: configTree).first?.badge == badge)
        let resolved = ResolvedConfigurationEngine().resolve(at: root, in: configTree, ruleKinds: Self.ruleKinds)
        let notice = ConfigMapPresenter().display(for: resolved, in: configTree).onlyRulesNotice
        #expect(notice?.lowercased().hasPrefix(badge) ?? !badge.hasPrefix("only"))
    }

    nonisolated private static let twoCustomRules =
        "custom_rules:\n  no_print: {regex: print}\n  no_dump: {regex: dump}\n"
}
