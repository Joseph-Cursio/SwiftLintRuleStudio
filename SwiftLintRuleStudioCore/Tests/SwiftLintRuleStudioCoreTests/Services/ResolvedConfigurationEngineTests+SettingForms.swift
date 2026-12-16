//
//  ResolvedConfigurationEngineTests+SettingForms.swift
//  SwiftLintRuleStudioTests
//
//  The ways a file can write a rule's settings besides a block or a number: a
//  severity on its own and a list of levels. The YAML engine keeps both as unmodeled
//  keys, so a Config Map that read only `rules` missed them (#151).
//

@testable import SwiftLintRuleStudioCore
import Testing

extension ResolvedConfigurationEngineTests {
    @Test("a severity on its own overrides the parent's, whichever layer writes it as a block")
    @MainActor
    func testBareSeverityOverridesAncestor() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("force_cast: error\nforce_try:\n  severity: error\n", at: "", in: root)
        try writeConfig("force_cast:\n  severity: warning\nforce_try: warning\n", at: "Sub", in: root)

        let resolved = resolve(at: "Sub", in: root)
        for rule in ["force_cast", "force_try"] {
            let setting = try #require(resolved.configuration(for: rule))
            #expect(setting.configuration.severity == .warning)
            #expect(setting.setBy.displayName == "Sub")
            #expect(setting.previousConfiguration?.severity == .error)
            #expect(setting.previousSetBy?.isRoot == true)
        }
    }

    @Test("a severity on its own under an alias is the rule's own setting")
    @MainActor
    func testBareSeverityUnderAlias() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("if_let_shadowing: error\n", at: "", in: root)
        try writeConfig("shorthand_optional_binding: warning\n", at: "Sub", in: root)

        let resolved = resolve(at: "Sub", in: root)
        #expect(resolved.ruleConfigurations.map(\.identifier) == ["shorthand_optional_binding"])
        #expect(resolved.ruleConfigurations.first?.configuration.severity == .warning)
        #expect(resolved.ruleConfigurations.first?.overridesAncestor == true)
    }

    @Test("a list of levels replaces the parent's number")
    @MainActor
    func testLevelListOverridesAncestor() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("line_length: 120\n", at: "", in: root)
        try writeConfig("line_length: [150, 200]\n", at: "Sub", in: root)

        let setting = try #require(resolve(at: "Sub", in: root).configuration(for: "line_length"))
        #expect(setting.configuration.parameters?["warning"]?.value as? Int == 150)
        #expect(setting.configuration.parameters?["error"]?.value as? Int == 200)
        #expect(setting.previousConfiguration?.parameters?["warning"]?.value as? Int == 120)
    }

    @Test("a key with no value, and SwiftLint's own options, aren't settings of a rule")
    @MainActor
    func testKeysThatAreNotSettings() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("force_cast:\nstrict: true\nwarning_threshold: 5\nforce_try: error\n", at: "", in: root)

        let tree = ConfigTreeDiscovery().discover(in: root)
        let resolved = ResolvedConfigurationEngine().resolve(at: root, in: tree)
        #expect(resolved.ruleConfigurations.map(\.identifier) == ["force_try"])
        #expect(ConfigMapPresenter().treeRows(for: tree).first?.badge == "1 configured")
    }
}
