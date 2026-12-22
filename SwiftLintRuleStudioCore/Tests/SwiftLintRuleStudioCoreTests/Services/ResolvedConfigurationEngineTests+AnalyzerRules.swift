//
//  ResolvedConfigurationEngineTests+AnalyzerRules.swift
//  SwiftLintRuleStudioCoreTests
//
//  `analyzer_rules` across layers. SwiftLint reads them as opt-ins (`RulesMode.init`), so a
//  config that lists a rule there turns it on over a config beneath it that disables it (#179).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

extension ResolvedConfigurationEngineTests {
    private static let disables = "disabled_rules:\n  - unused_import\n"
    private static let lists = "analyzer_rules:\n  - unused_import\n"

    @Test("a nested config's analyzer_rules turn back on a rule the root disables")
    @MainActor
    func testNestedAnalyzerRulesTurnRuleBackOn() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(Self.disables, at: "", in: root)
        try writeConfig(Self.lists, at: "Sub", in: root)

        #expect(resolve(at: "", in: root).disablingLayer(for: "unused_import")?.isRoot == true)

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.disabledRules.isEmpty)
        #expect(atSub.analyzerRules.map(\.identifier) == ["unused_import"])
        #expect(atSub.analyzerRules.first?.setBy.displayName == "Sub")
    }

    @Test("a child_config's analyzer_rules turn back on a rule the root disables")
    @MainActor
    func testChildConfigAnalyzerRulesTurnRuleBackOn() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(Self.disables + "child_config: child.yml\n", at: "", in: root)
        try Self.lists.write(to: root.appendingPathComponent("child.yml"), atomically: true, encoding: .utf8)

        let resolved = resolve(at: "", in: root)
        #expect(resolved.disabledRules.isEmpty)
        #expect(resolved.analyzerRules.map(\.setBy.displayName) == ["child.yml"])
    }

    @Test("the last config to turn a rule on is the one that set it, in whichever list")
    @MainActor
    func testLastListToTurnRuleOnIsAttributed() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("opt_in_rules:\n  - unused_import\n", at: "", in: root)
        try writeConfig(Self.lists, at: "Sub", in: root)

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.optInRules.map(\.setBy.displayName) == ["Sub"])
        #expect(atSub.analyzerRules.map(\.setBy.displayName) == ["Sub"])
        #expect(resolve(at: "", in: root).analyzerRules.isEmpty)
    }

    @Test("a rule one config both disables and lists under analyzer_rules stays off")
    @MainActor
    func testSameConfigDisablesItsAnalyzerRule() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(Self.disables, at: "", in: root)
        try writeConfig(Self.disables + Self.lists, at: "Sub", in: root)

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.disablingLayer(for: "unused_import")?.displayName == "Sub")
        #expect(atSub.analyzerRules.isEmpty)
    }

    @Test("disabled_rules take a rule out of the analyzer_rules of the config above")
    @MainActor
    func testDisablingAParentsAnalyzerRule() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(Self.lists, at: "", in: root)
        try writeConfig(Self.disables, at: "Sub", in: root)

        let atSub = resolve(at: "Sub", in: root)
        #expect(atSub.disablingLayer(for: "unused_import")?.displayName == "Sub")
        #expect(atSub.analyzerRules.isEmpty)
    }
}
