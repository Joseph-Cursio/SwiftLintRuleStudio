//
//  LinkedConfigSettingsTests.swift
//  SwiftLintRuleStudioTests
//
//  Rule Detail and Set Severity with rules whose settings a `parent_config` or `child_config` has (issue #312).
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

@MainActor
@Suite("Settings a linked config has")
struct LinkedConfigSettingsTests {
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
        linked: String,
        run body: (_ workspace: Workspace, _ config: URL) async throws -> Void
    ) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LinkedConfigSettingsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent(".swiftlint.yml")
        try own.write(to: config, atomically: true, encoding: .utf8)
        try linked.write(to: root.appendingPathComponent("linked.yml"), atomically: true, encoding: .utf8)
        try await body(Workspace(path: root), config)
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

    private static let lineLength = Rule(
        id: "line_length",
        name: "Line Length",
        description: "",
        category: .metrics,
        isOptIn: false,
        parameters: [
            RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120)),
            RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200)),
            RuleParameter(name: "ignores_urls", type: .boolean, defaultValue: AnyCodable(false)),
        ]
    )
    private static let limits = "line_length: [100, 150]\n"

    private static func makeDetail(_ config: URL) throws -> RuleDetailViewModel {
        let viewModel = RuleDetailViewModel(rule: lineLength, yamlEngine: YAMLConfigurationEngine(configPath: config))
        try viewModel.loadConfiguration()
        return viewModel
    }

    @Test("Rule Detail shows the options of the parent config, and a save of one keeps the others")
    func detailKeepsParentOptions() async throws {
        try await Self.withWorkspace(own: Self.parent, linked: Self.limits) { _, config in
            let viewModel = try Self.makeDetail(config)
            #expect(viewModel.linkedSource == .parentConfig("linked.yml"))
            #expect(viewModel.parameterValues == ["warning": AnyCodable(100), "error": AnyCodable(150)])
            #expect(viewModel.pendingChanges == nil)

            viewModel.updateParameter("ignores_urls", value: AnyCodable(true))
            #expect(viewModel.generateDiff()?.after.contains("error: 150") == true)
            try viewModel.saveConfiguration()
            #expect(viewModel.linkedSource == nil)
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.parent
                + "line_length:\n  error: 150\n  ignores_urls: true\n  warning: 100\n")
        }
    }

    @Test("Turning a rule off and on again in Rule Detail leaves its settings to the parent config")
    func detailTogglesAlone() async throws {
        let own = Self.parent + "disabled_rules:\n  - line_length\n"
        try await Self.withWorkspace(own: own, linked: Self.limits) { _, config in
            let viewModel = try Self.makeDetail(config)
            viewModel.updateEnabled(true)
            try viewModel.saveConfiguration()
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.parent)
            #expect(viewModel.linkedSource == .parentConfig("linked.yml"))
        }
    }

    @Test("A rule can be turned on though the child config names it without a value", arguments: [
        "line_length:\n", "line_length: 3.5\n", "line_length: [a]\n", "line_length: {}\n",
    ])
    func detailTurnsOnRuleOfChild(linked: String) async throws {
        try await Self.withWorkspace(own: Self.child + "disabled_rules: [line_length]\n", linked: linked) { _, config in
            let viewModel = try Self.makeDetail(config)
            #expect(viewModel.linkedSource == .childConfig("linked.yml"))
            viewModel.updateEnabled(true)
            try viewModel.saveConfiguration()
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.child)

            viewModel.updateParameter("warning", value: AnyCodable(130))
            #expect(throws: YAMLConfigError.self) { try viewModel.saveConfiguration() }
        }
    }

    @Test("Simulate Impact gets the defaults that a save writes over the parent config's options")
    func detailSimulatesDefaults() async throws {
        try await Self.withWorkspace(own: Self.parent, linked: Self.limits) { _, config in
            let viewModel = try Self.makeDetail(config)
            viewModel.updateParameter("warning", value: AnyCodable(120))
            viewModel.updateParameter("error", value: AnyCodable(200))
            #expect(viewModel.parametersToPersist() == ["warning": AnyCodable(120), "error": AnyCodable(200)])
        }
    }

    @Test("Rule Detail refuses to change an option the child config has, and saves nothing")
    func detailRefusesChildOptions() async throws {
        try await Self.withWorkspace(own: Self.child, linked: Self.limits) { _, config in
            let viewModel = try Self.makeDetail(config)
            #expect(viewModel.linkedSource == .childConfig("linked.yml"))
            viewModel.updateParameter("warning", value: AnyCodable(130))
            #expect(throws: YAMLConfigError.self) { try viewModel.saveConfiguration() }
            #expect(viewModel.saveError?.localizedDescription.contains("Change linked.yml instead") == true)
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.child)
        }
    }

    @Test("Set Severity keeps the parent config's options")
    func browserSeverityKeepsOptions() async throws {
        let linked = "todo:\n  only: [FIXME]\n"
        try await Self.withWorkspace(own: Self.parent, linked: linked) { _, config in
            let viewModel = Self.makeBrowser(selecting: ["todo"])
            viewModel.setSeverityForSelected(.error, yamlEngine: YAMLConfigurationEngine(configPath: config))
            try viewModel.saveBulkChanges()
            #expect(try String(contentsOf: config, encoding: .utf8) == Self.parent
                + "todo:\n  only:\n    - FIXME\n  severity: error\n")
        }
    }

    @Test("Set Severity leaves out the rule whose settings the child config has, with a note")
    func browserSeverityNotes() async throws {
        try await Self.withWorkspace(own: Self.child, linked: "todo: warning\n") { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name", "todo"])
            let engine = YAMLConfigurationEngine(configPath: config)
            viewModel.setSeverityForSelected(.error, yamlEngine: engine)
            #expect(viewModel.bulkNote?.contains("linked.yml has the settings of todo.") == true)
            try viewModel.saveBulkChanges()
            #expect(try String(contentsOf: config, encoding: .utf8)
                == Self.child + "identifier_name:\n  severity: error\n")

            viewModel.selectedRuleIds = ["todo"]
            viewModel.setSeverityForSelected(.error, yamlEngine: engine)
            #expect(viewModel.bulkDiff == nil)
            #expect(viewModel.bulkOperationError?.contains("linked.yml has the settings of todo.") == true)
        }
    }

    @Test("Set Severity writes nothing for a rule the child config names without a value")
    func browserSeverityLeavesOutBlankRule() async throws {
        try await Self.withWorkspace(own: Self.child, linked: "todo:\n") { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name", "todo"])
            viewModel.setSeverityForSelected(.error, yamlEngine: YAMLConfigurationEngine(configPath: config))
            #expect(viewModel.bulkNote?.contains("linked.yml has the settings of todo.") == true)
            try viewModel.saveBulkChanges()
            #expect(try String(contentsOf: config, encoding: .utf8)
                == Self.child + "identifier_name:\n  severity: error\n")
        }
    }

    @Test("When Set Severity can set none of the rules, it gives each reason")
    func browserSeverityGivesEachReason() async throws {
        let own = Self.child + "disabled_rules: [identifier_name]\n"
        try await Self.withWorkspace(own: own, linked: "todo: warning\n") { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name", "todo"])
            viewModel.setSeverityForSelected(.error, yamlEngine: YAMLConfigurationEngine(configPath: config))
            #expect(viewModel.bulkDiff == nil)
            let message = try #require(viewModel.bulkOperationError)
            #expect(message.contains("identifier_name"))
            #expect(message.contains("linked.yml has the settings of todo."))
        }
    }

    @Test("Set Severity leaves a severity the parent config gives already out of the file")
    func browserSeverityOfParent() async throws {
        try await Self.withWorkspace(own: Self.parent, linked: "todo: error\n") { _, config in
            let viewModel = Self.makeBrowser(selecting: ["identifier_name", "todo"])
            viewModel.setSeverityForSelected(.error, yamlEngine: YAMLConfigurationEngine(configPath: config))
            try viewModel.saveBulkChanges()
            #expect(try String(contentsOf: config, encoding: .utf8)
                == Self.parent + "identifier_name:\n  severity: error\n")
        }
    }

    @Test("Rule Detail names the file the rule's settings come from, while the rule is on")
    func detailNotice() async throws {
        func notice(own: String) async throws -> String? {
            var text: String?
            try await Self.withWorkspace(own: own, linked: Self.limits) { _, config in
                let viewModel = try Self.makeDetail(config)
                let view = RuleDetailView(rule: Self.lineLength, viewModel: viewModel)
                let section = try view.configurationView(model: viewModel, isSimulating: false).inspect()
                let found = try? section.find(viewWithAccessibilityIdentifier: "RuleDetailLinkedSettingsNotice")
                text = try found?.find(ViewType.Text.self).string()
            }
            return text
        }
        #expect(try await notice(own: Self.parent) == LinkedSettingsSource.parentConfig("linked.yml").settingsNotice)
        #expect(try await notice(own: Self.child) == LinkedSettingsSource.childConfig("linked.yml").settingsNotice)
        #expect(try await notice(own: Self.parent + "line_length: 90\n") == nil)
        #expect(try await notice(own: Self.parent + "disabled_rules: [line_length]\n") == nil)
    }
}
