//
//  RejectedCustomRulesAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  Which custom rules the app takes for ones that can run, checked against the linked SwiftLint, which drops a
//  custom rule whose settings it can't use (issue #267).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("The app drops the custom rules the linked SwiftLint drops")
struct RejectedCustomRulesAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe

    /// The settings of a custom rule, as a YAML flow mapping, or whatever else is in its place.
    nonisolated private static let settings = [
        "{regex: mark}",
        "{name: No regex}", "{regex: }", "{regex: 12}", "{regex: 1.5}", "{regex: true}", "{regex: yes}",
        "{regex: '12'}", "{regex: ''}", "{regex: 2024-01-01}", "{regex: [mark]}", "mark", "[mark]", "",
        "{regex: 'mark('}", "{regex: '(mark'}", "{regex: '[mark'}", "{regex: '*'}", "{regex: '(?<name>mark)'}",
        "{regex: mark, severity: high}", "{regex: mark, severity: Error}", "{regex: mark, severity: 1}",
        "{regex: mark, severity: }", "{regex: mark, severity: true}", "{regex: mark, severity: [error]}",
        "{regex: mark, capture_group: 0}", "{regex: mark, capture_group: 1}", "{regex: (mark), capture_group: 1}",
        "{regex: (mark), capture_group: -1}", "{regex: mark, capture_group: '3'}", "{regex: mark, capture_group: 1.0}",
        "{regex: '(?:mark)', capture_group: 1}",
        "{regex: mark, execution_mode: fast}", "{regex: mark, execution_mode: swiftsyntax}",
        "{regex: mark, execution_mode: SwiftSyntax}", "{regex: mark, execution_mode: default}",
        "{regex: mark, execution_mode: 1}",
        "{regex: mark, match_kinds: [identifer]}", "{regex: mark, match_kinds: identifier}",
        "{regex: mark, match_kinds: comment.mark}", "{regex: mark, match_kinds: [Comment, attribute.builtin]}",
        "{regex: mark, match_kinds: [operator, pounddirective.keyword]}", "{regex: mark, match_kinds: []}",
        "{regex: mark, match_kinds: [comment, 1]}", "{regex: mark, match_kinds: }",
        "{regex: mark, excluded_match_kinds: [strings]}", "{regex: mark, excluded_match_kinds: [string]}",
        "{regex: mark, match_kinds: [string], excluded_match_kinds: [comment]}",
        "{regex: mark, match_kinds: [], excluded_match_kinds: []}",
        "{regex: mark, match_kinds: [string], excluded_match_kinds: 1}",
        "{regex: mark, included: '('}", "{regex: mark, included: 'Sources/.*'}", "{regex: mark, included: [a, '(']}",
        "{regex: mark, included: ['(', 1]}", "{regex: mark, included: 1}", "{regex: mark, excluded: '*.swift'}",
        "{regex: mark, excluded: ['Tests/.*']}", "{regex: mark, excluded: [ '[' ]}",
        "{regex: '${HOME}'}", "{regex: '${NO_SUCH_VARIABLE_267}'}",
        "{regex: mark, message: 1, name: 2, unknown: x}",
        "{<<: {regex: mark, severity: high}, severity: error}", "{<<: {regex: mark, severity: high}}",
    ]

    @Test("One with settings SwiftLint can't use", arguments: settings)
    func agrees(settings: String) throws {
        try Self.check("  tried: \(settings)\n", "\(settings)")
    }

    @Test("Every one beneath a setting for them all that SwiftLint can't use", arguments: [
        "fast", "swiftsyntax", "sourcekit", "default", "1", "", "[fast]",
    ])
    func defaultExecutionMode(mode: String) throws {
        try Self.check("  default_execution_mode: \(mode)\n  tried: {regex: mark}\n", "\(mode)")
    }

    /// Another custom rule runs besides, but for one that takes them all down.
    private static func check(_ customRules: String, _ label: Comment) throws {
        let yaml = "only_rules: [colon, custom_rules]\ncustom_rules:\n  plain: {regex: mark}\n" + customRules
        let (repository, workspace) = try ResolvedConfigReferencedAgreementTests.makeWorkspace(
            .init(name: "", files: [".swiftlint.yml": yaml], chain: [], runs: false)
        )
        defer { try? FileManager.default.removeItem(at: repository) }
        let swiftLint = try Probe.rulesAndCustomRules(for: "Sources/Probe.swift", in: workspace)
        let config = try YAMLConfigurationEngine.parse(yaml)
        #expect(config.ruleListSequence.customRulesThatRun == swiftLint.customRules, label)
    }
}
