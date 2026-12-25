//
//  YAMLConfigUntouchedFilesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Reading a file that nothing changes, so that a copy of it says the same to SwiftLint.
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import Testing

struct YAMLConfigUntouchedFilesTests {
    /// What `yaml` says once it is read as a file nothing changes, and written.
    private func copy(of yaml: String) throws -> [String: Any] {
        let url = FileManager.default.temporaryDirectory.appending(path: "Untouched-\(UUID().uuidString).yml")
        defer { try? FileManager.default.removeItem(at: url) }
        try yaml.write(to: url, atomically: true, encoding: .utf8)
        let written = try YAMLConfigurationEngine.serialize(YAMLConfigurationEngine.loadUntouchedConfig(at: url))
        return try values(in: written)
    }

    private func values(in yaml: String) throws -> [String: Any] {
        try YAMLConfigurationEngine.nodeToDictionary(#require(try ConfigurationYAML.compose(yaml)))
    }

    @Test("an entry that sets nothing stays", arguments: [
        "{}", "true", "false", "True", "~", "{enabled: true}", "{enabled: false}", "{enabled: 'no'}", "{severity: 3}",
        "{severity: ~}", "{severity: 3, warning: 80}", "[]", "'true'", "abc",
    ])
    func keepsEntriesThatSetNothing(value: String) throws {
        let source = "line_length: \(value)\ntodo: error\n"

        #expect(try LayoutPreservingEdit.sameValue(copy(of: source), values(in: source)))
    }

    @Test("a block with `enabled: false` keeps its settings, and turns nothing off")
    func keepsSettingsOfSwitchedOffRules() throws {
        let written = try copy(of: "line_length:\n  enabled: false\n  warning: 80\n")

        #expect((written["line_length"] as? [String: Any])?["warning"] as? Int == 80)
        #expect(written["disabled_rules"] == nil)
    }

    @Test("a `rules` block becomes no `disabled_rules`")
    func dropsLegacyRulesBlock() throws {
        let written = try copy(of: "rules:\n  todo: false\nopt_in_rules: [empty_count]\n")

        #expect(written.keys.sorted() == ["opt_in_rules"])
    }
}
