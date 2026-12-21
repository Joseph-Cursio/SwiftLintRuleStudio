//
//  LinkedConfigRuleTests.swift
//  SwiftLintRuleStudioTests
//
//  Rule Audit, the Rule Browser and Rule Detail with rules that a `parent_config` or `child_config`
//  turns off: each shows them as off, turns on those it can, and says why it can't turn on the rest
//  (issue #215).
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("Rules a linked config turns off")
struct LinkedConfigRuleTests {
    private static let identifierName = Rule(
        id: "identifier_name", name: "Identifier Name", description: "", category: .style, isOptIn: false
    )
    private static let todo = Rule(id: "todo", name: "Todo", description: "", category: .lint, isOptIn: false)
    private static let rules = [identifierName, todo]

    private static let parent = "parent_config: linked.yml\n"
    private static let child = "child_config: linked.yml\n"

    /// A workspace whose `.swiftlint.yml` holds `own`, beside the `linked` config it pulls in.
    private static func withWorkspace(
        own: String,
        linked: String = "disabled_rules:\n  - identifier_name\n",
        run body: (_ workspace: Workspace, _ config: URL) async throws -> Void
    ) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedConfigRuleTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent(".swiftlint.yml")
        try own.write(to: config, atomically: true, encoding: .utf8)
        try linked.write(to: root.appendingPathComponent("linked.yml"), atomically: true, encoding: .utf8)
        try await body(Workspace(path: root), config)
    }

    private static func isOn(_ rule: Rule, in config: URL) throws -> Bool {
        try RuleEnablementResolver.isRuleEnabled(
            rule,
            config: ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: config)
        )
    }

    private static func makeBrowser(selecting ruleIds: Set<String>) -> RuleBrowserViewModel {
        let cacheManager = CacheManager()
        let registry = RuleRegistry(
            swiftLintCLI: SwiftLintCLIActor(cacheManager: cacheManager),
            cacheManager: cacheManager
        )
        registry.setRulesForTesting(rules)
        let viewModel = RuleBrowserViewModel(ruleRegistry: registry)
        viewModel.selectedRuleIds = ruleIds
        return viewModel
    }

    // MARK: - Rule Audit

    @Test("The audit measures a rule its parent config turns off, and Enable turns it on")
    func auditEnables() async throws {
        try await Self.withWorkspace(own: Self.parent) { workspace, config in
            let loaded = RuleAuditView.loadConfiguration(for: workspace)
            #expect(RuleAuditView.partitionRules(Self.rules, config: loaded).disabled.map(\.id) == ["identifier_name"])

            let outcome = try RuleAuditView.enableRules(["identifier_name"], configPath: config, rules: Self.rules)
            #expect(outcome.enabled == ["identifier_name"])
            #expect(outcome.refusal == nil)
            #expect(try String(contentsOf: config, encoding: .utf8)
                == Self.parent + "opt_in_rules:\n  - identifier_name\n")
            #expect(try Self.isOn(Self.identifierName, in: config))
        }
    }

    @Test("Enable leaves out a rule its child config turns off, says why, and turns on the others")
    func auditLeavesOut() async throws {
        try await Self.withWorkspace(own: Self.child + "disabled_rules:\n  - todo\n") { _, config in
            let outcome = try RuleAuditView.enableRules(
                ["identifier_name", "todo"], configPath: config, rules: Self.rules
            )
            #expect(outcome.enabled == ["todo"])
            let reason = try #require(outcome.refusal).localizedDescription
            #expect(reason.contains("linked.yml decides whether identifier_name"))
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.child)
        }
    }

    @Test("Enable writes nothing when the child config decides every rule")
    func auditRefuses() async throws {
        let own = Self.child + "# as it was\ndisabled_rules: [identifier_name]\n"
        try await Self.withWorkspace(own: own) { _, config in
            let outcome = try RuleAuditView.enableRules(["identifier_name"], configPath: config, rules: Self.rules)
            #expect(outcome.enabled.isEmpty)
            #expect(outcome.refusal != nil)
            #expect(try String(contentsOf: config, encoding: .utf8) == own)
        }
    }

    // MARK: - Rule Browser

    @Test("The browser previews and saves turning on a rule its parent config turns off")
    func browserEnables() async throws {
        try await Self.withWorkspace(own: Self.parent) { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name"])
            let engine = YAMLConfigurationEngine(configPath: config)
            viewModel.enableSelectedRules(yamlEngine: engine)
            #expect(viewModel.bulkDiff?.changes?.turnedOn == ["identifier_name"])
            #expect(viewModel.bulkNote == nil)

            try viewModel.saveBulkChanges(yamlEngine: engine)
            #expect(try Self.isOn(Self.identifierName, in: config))
        }
    }

    @Test("The browser previews the rules it can turn on, with a note about the one it can't")
    func browserNotes() async throws {
        try await Self.withWorkspace(own: Self.child + "disabled_rules:\n  - todo\n") { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name", "todo"])
            viewModel.enableSelectedRules(yamlEngine: YAMLConfigurationEngine(configPath: config))
            #expect(viewModel.bulkDiff?.changes?.turnedOn == ["todo"])
            #expect(viewModel.bulkNote?.contains("linked.yml") == true)
            #expect(viewModel.bulkOperationError == nil)
        }
    }

    @Test("The browser says why, with no preview, when the child config decides the only rule selected")
    func browserRefuses() async throws {
        let linked = "opt_in_rules:\n  - identifier_name\n"
        try await Self.withWorkspace(own: Self.child, linked: linked) { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name"])
            viewModel.disableSelectedRules(yamlEngine: YAMLConfigurationEngine(configPath: config))
            #expect(viewModel.bulkDiff == nil)
            #expect(viewModel.bulkOperationError?.contains("can't turn the rule off") == true)
        }
    }

    /// The child config decides one, and only_rules can do without the other.
    @Test("Turning off every rule in only_rules leaves out the one the child config turns on")
    func browserChecksChildFirst() async throws {
        let own = Self.child + "only_rules:\n  - identifier_name\n  - todo\n"
        try await Self.withWorkspace(own: own, linked: "opt_in_rules:\n  - identifier_name\n") { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name", "todo"])
            viewModel.disableSelectedRules(yamlEngine: YAMLConfigurationEngine(configPath: config))
            #expect(viewModel.bulkDiff?.changes?.turnedOff == ["todo"])
            #expect(viewModel.bulkNote?.contains("linked.yml decides whether identifier_name") == true)
            #expect(viewModel.bulkOperationError == nil)
        }
    }

    // MARK: - Rule-lists repair

    @Test("The repair preview counts the rules a child config adds")
    func repairPreview() async throws {
        let own = Self.child + "only_rules:\n  - todo\ndisabled_rules:\n  - force_cast\n"
        try await Self.withWorkspace(own: own, linked: "opt_in_rules:\n  - empty_count\n") { _, config in
            let viewModel = RuleListsFixViewModel(configPath: config)
            viewModel.prepareFix()
            #expect(viewModel.diff?.changes?.turnedOn == ["empty_count"])
        }
    }

    // MARK: - Rule Detail

    @Test("Rule Detail names the child config that turns on the only rule in only_rules")
    func detailChecksChildFirst() async throws {
        let own = Self.child + "only_rules:\n  - identifier_name\n"
        try await Self.withWorkspace(own: own, linked: "opt_in_rules:\n  - identifier_name\n") { _, config in
            let viewModel = RuleDetailViewModel(
                rule: Self.identifierName,
                yamlEngine: YAMLConfigurationEngine(configPath: config)
            )
            try viewModel.loadConfiguration()
            viewModel.updateEnabled(false)
            #expect(throws: YAMLConfigError.self) { try viewModel.saveConfiguration() }
            #expect(viewModel.saveError?.localizedDescription.contains("linked.yml") == true)
        }
    }

    @Test("Rule Detail shows a rule its parent config turns off as off, and turns it on")
    func detailEnables() async throws {
        try await Self.withWorkspace(own: Self.parent) { _, config in
            let viewModel = RuleDetailViewModel(
                rule: Self.identifierName,
                yamlEngine: YAMLConfigurationEngine(configPath: config)
            )
            try viewModel.loadConfiguration()
            #expect(!viewModel.isEnabled)

            viewModel.updateEnabled(true)
            #expect(viewModel.generateDiff()?.changes?.turnedOn == ["identifier_name"])
            try viewModel.saveConfiguration()
            #expect(try Self.isOn(Self.identifierName, in: config))
        }
    }

    @Test("Rule Detail refuses to turn on a rule its child config turns off, and saves nothing")
    func detailRefuses() async throws {
        try await Self.withWorkspace(own: Self.child) { _, config in
            let viewModel = RuleDetailViewModel(
                rule: Self.identifierName,
                yamlEngine: YAMLConfigurationEngine(configPath: config)
            )
            try viewModel.loadConfiguration()
            #expect(!viewModel.isEnabled)

            viewModel.updateEnabled(true)
            #expect(throws: YAMLConfigError.self) { try viewModel.saveConfiguration() }
            #expect(viewModel.saveError?.localizedDescription.contains("linked.yml") == true)
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.child)
        }
    }
}
