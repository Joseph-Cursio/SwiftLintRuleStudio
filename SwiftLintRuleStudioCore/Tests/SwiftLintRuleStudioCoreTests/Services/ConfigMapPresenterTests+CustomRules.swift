//
//  ConfigMapPresenterTests+CustomRules.swift
//  SwiftLintRuleStudioCoreTests
//
//  What the Config Map shows for custom rules, which SwiftLint takes by name beneath an `only_rules` (#265).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

extension ConfigMapPresenterTests {
    private static let twoRules = "custom_rules:\n  no_dump: {regex: dump}\n  no_print: {regex: print}\n"

    /// What the map shows for `Sub`, each rule as `rule: state, set by`. `files` are by their path from the root.
    @MainActor
    private func mapOfSub(
        _ files: [String: String],
        ruleKinds: RuleKinds = .unknown
    ) throws -> (rows: [String], notice: String?) {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        for (path, yaml) in files {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try yaml.write(to: file, atomically: true, encoding: .utf8)
        }
        let configTree = tree(in: root)
        let resolved = ResolvedConfigurationEngine().resolve(
            at: root.appendingPathComponent("Sub", isDirectory: true),
            in: configTree,
            ruleKinds: ruleKinds
        )
        let display = ConfigMapPresenter().display(for: resolved, in: configTree)
        return (display.ruleRows.map { "\($0.id): \($0.state), \($0.setBy)" }, display.onlyRulesNotice)
    }

    @Test("custom_rules is on by the file that started the first custom rule running, not by a later one")
    @MainActor
    func testCustomRulesStarted() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [todo]\nchild_config: strict.yml\n" + Self.twoRules,
            "strict.yml": "opt_in_rules: [no_dump]\n",
            "Sub/.swiftlint.yml": "opt_in_rules: [custom_rules, no_print]\n",
        ])
        #expect(map.rows == [
            "custom_rules: on (only_rules), strict.yml",
            "no_dump: on (opt-in), strict.yml",
            "no_print: on (opt-in), Sub",
            "todo: on (only_rules), root",
        ])
        #expect(map.notice == "Only 3 rules run here — only_rules set by root.")
    }

    @Test("A folder's own custom rule runs while the root's only_rules has custom_rules")
    @MainActor
    func testFoldersOwnCustomRule() throws {
        let sub = "custom_rules:\n  no_dump: {regex: dump}\n"
        let listed = try mapOfSub([".swiftlint.yml": "only_rules: [custom_rules]\n", "Sub/.swiftlint.yml": sub])
        #expect(listed.rows == ["custom_rules: on (only_rules), Sub", "no_dump: on (only_rules), Sub"])
        #expect(listed.notice == "Only 1 rule runs here — only_rules set by root.")

        let notListed = try mapOfSub([".swiftlint.yml": "only_rules: [todo]\n", "Sub/.swiftlint.yml": sub])
        #expect(notListed.rows == ["todo: on (only_rules), root"])
    }

    @Test("A custom rule turned on before the file that defines it stays off")
    @MainActor
    func testDefinedLater() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [todo]\nchild_config: strict.yml\n",
            "strict.yml": "opt_in_rules: [no_print]\n",
            "Sub/.swiftlint.yml": Self.twoRules,
        ])
        #expect(map.rows == ["no_print: off (defined later), strict.yml", "todo: on (only_rules), root"])
    }

    @Test("Without an only_rules, a custom rule a list turns on is off while custom_rules is")
    @MainActor
    func testCustomRulesOff() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "opt_in_rules: [no_print]\n" + Self.twoRules,
            "Sub/.swiftlint.yml": "disabled_rules: [custom_rules]\n",
        ])
        #expect(map.rows == ["custom_rules: off (disabled), Sub", "no_print: off (disabled), Sub"])
    }

    @Test("A custom rule named like one of SwiftLint's own doesn't change what the map shows for that one")
    @MainActor
    func testSharedName() throws {
        let kinds = RuleKinds([
            Rule(id: "empty_count", name: "", description: "", category: .lint, isOptIn: true),
        ])
        let map = try mapOfSub([
            ".swiftlint.yml": "opt_in_rules: [empty_count]\ncustom_rules:\n  empty_count: {regex: count}\n",
            "Sub/.swiftlint.yml": "disabled_rules: [custom_rules]\n",
        ], ruleKinds: kinds)
        #expect(map.rows == ["custom_rules: off (disabled), Sub", "empty_count: on (opt-in), root"])

        // SwiftLint knows the name before the custom rule is defined, so here it runs both.
        let beneathOnly = try mapOfSub([
            ".swiftlint.yml": "only_rules: [empty_count]\nchild_config: strict.yml\n",
            "strict.yml": "disabled_rules: [todo]\n",
            "Sub/.swiftlint.yml": "custom_rules:\n  empty_count: {regex: count}\n",
        ], ruleKinds: kinds)
        #expect(beneathOnly.rows == [
            "custom_rules: on (only_rules), root",
            "empty_count: on (only_rules), root",
            "todo: off (disabled), strict.yml",
        ])
    }

    @Test("A custom rule SwiftLint rejects is off by the file that defines it, whichever list turns it on")
    @MainActor
    func testRejected() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [todo, custom_rules, no_dump]\ncustom_rules:\n"
                + "  no_dump: {message: No regex}\n  no_print: {regex: print, severity: high}\n",
            "Sub/.swiftlint.yml": "opt_in_rules: [no_print]\n",
        ])
        #expect(map.rows == [
            "custom_rules: off (no custom rule named), root",
            "no_dump: off (invalid settings), root",
            "no_print: off (invalid settings), root",
            "todo: on (only_rules), root",
        ])
        #expect(map.notice == "Only 1 rule runs here — only_rules set by root.")
    }

    @Test("A file's row doesn't count a custom rule SwiftLint rejects that its only_rules names")
    @MainActor
    func testRejectedInBadge() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try "only_rules: [todo, custom_rules, no_dump]\ncustom_rules:\n  no_dump: {regex: 1}\n  no_print: {regex: x}\n"
            .write(to: root.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        #expect(ConfigMapPresenter().treeRows(for: tree(in: root)).map(\.badge) == ["only 2 rules"])
    }

    @Test("A custom rule SwiftLint rejects in one file runs as another file defines it")
    @MainActor
    func testRejectedInOneFile() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [custom_rules]\ncustom_rules:\n  no_print: {regex: print}\n",
            "Sub/.swiftlint.yml": "custom_rules:\n  no_print: {regex: 'print('}\n",
        ])
        #expect(map.rows == ["custom_rules: on (only_rules), root", "no_print: on (only_rules), root"])
    }

    @Test("Settings SwiftLint rejects change nothing for a disabled custom rule, or one named like a built-in rule")
    @MainActor
    func testRejectedAndOff() throws {
        let kinds = RuleKinds([
            Rule(id: "empty_count", name: "", description: "", category: .lint, isOptIn: true),
        ])
        let map = try mapOfSub([
            ".swiftlint.yml": "opt_in_rules: [empty_count]\ndisabled_rules: [no_print]\n"
                + "custom_rules:\n  empty_count: {regex: 1}\n  no_print: {regex: 1}\n  no_dump: {regex: 1}\n",
        ], ruleKinds: kinds)
        #expect(map.rows == [
            "empty_count: on (opt-in), root",
            "no_dump: off (invalid settings), root",
            "no_print: off (disabled), root",
        ])
    }

    @Test("custom_rules is on by the file that turned on a custom rule that still runs")
    @MainActor
    func testCustomRulesSwapped() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [todo]\nchild_config: strict.yml\n" + Self.twoRules,
            "strict.yml": "opt_in_rules: [no_dump]\n",
            "Sub/.swiftlint.yml": "opt_in_rules: [no_print]\ndisabled_rules: [no_dump]\n",
        ])
        #expect(map.rows == [
            "custom_rules: on (only_rules), Sub",
            "no_dump: off (disabled), Sub",
            "no_print: on (opt-in), Sub",
            "todo: on (only_rules), root",
        ])
    }

    @Test("custom_rules listed after the file that stopped the custom rules shows as having no effect there")
    @MainActor
    func testListedAfterStopped() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [todo, no_print]\nchild_config: strict.yml\n" + Self.twoRules,
            "strict.yml": "disabled_rules: [no_print]\n",
            "Sub/.swiftlint.yml": "opt_in_rules: [custom_rules]\n",
        ])
        #expect(map.rows == [
            "custom_rules: off (no custom rule named), Sub",
            "no_print: off (disabled), strict.yml",
            "todo: on (only_rules), root",
        ])
    }

    @Test("custom_rules is off beneath an only_rules, and no rule in the count, where no file defines a custom rule")
    @MainActor
    func testNoCustomRules() throws {
        let map = try mapOfSub([
            ".swiftlint.yml": "only_rules: [custom_rules, todo]\n",
            "Sub/.swiftlint.yml": "line_length: 100\n",
        ])
        #expect(map.rows.contains("custom_rules: off (no custom rule named), root"))
        #expect(map.notice == "Only 1 rule runs here — only_rules set by root.")
    }
}
