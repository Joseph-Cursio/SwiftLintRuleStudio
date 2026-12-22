//
//  RuleBrowserWorkspaceSwitchTests.swift
//  SwiftLintRuleStudioTests
//
//  The Rules screen follows the configuration of the workspace that is open
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

// One at a time: views are hosted by the name of the test, which its cases share.
@Suite(.serialized)
@MainActor
struct RuleBrowserWorkspaceSwitchTests {

    private let container = DependencyContainer.createForTesting()

    /// A workspace whose `.swiftlint.yml` is `yaml`, or that has none.
    private func makeWorkspace(_ yaml: String?) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuleBrowserWorkspaceSwitch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "let value = 1\n".write(to: folder.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try yaml?.write(to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        return folder
    }

    /// Shows the Rules screen with default rules of these names. `function` is the test, whose name
    /// `ViewHosting.expel()` goes by.
    private func showRules(_ identifiers: [String], function: String = #function) {
        let registry = container.ruleRegistry
        registry.setRulesForTesting(identifiers.map { identifier in
            Rule(id: identifier, name: identifier, description: "", category: .style, isOptIn: false, isEnabled: true)
        })
        ViewHosting.host(
            view: RuleBrowserView(ruleRegistry: registry)
                .environment(\.ruleRegistry, registry)
                .environment(\.dependencies, container),
            function: function
        )
    }

    private var enabledRules: [String] {
        container.ruleRegistry.rules.filter(\.isEnabled).map(\.id)
    }

    private func waitUntilEnabled(_ identifiers: [String]) async {
        while enabledRules != identifiers, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(enabledRules == identifiers)
    }

    @Test(
        "opening another workspace with the Rules screen up shows its states",
        .timeLimit(.minutes(1)),
        arguments: [
            ("disabled_rules: [second_rule]\n", ["first_rule"]),
            // Not YAML, so SwiftLint runs its default rules.
            ("disabled_rules: [second_rule\n", ["first_rule", "second_rule"]),
        ]
    )
    func switchingWorkspace(configuration: String, enabled: [String]) async throws {
        let first = try makeWorkspace("disabled_rules: [first_rule]\n")
        let second = try makeWorkspace(configuration)
        defer { [first, second].forEach { try? FileManager.default.removeItem(at: $0) } }

        try container.workspaceManager.openWorkspace(at: first)
        showRules(["first_rule", "second_rule"])
        defer { ViewHosting.expel() }
        await waitUntilEnabled(["second_rule"])

        try container.workspaceManager.openWorkspace(at: second)
        await waitUntilEnabled(enabled)
    }

    @Test("creating the configuration with the Rules screen up shows its states", .timeLimit(.minutes(1)))
    func creatingConfiguration() async throws {
        let workspace = try makeWorkspace(nil)
        defer { try? FileManager.default.removeItem(at: workspace) }

        try container.workspaceManager.openWorkspace(at: workspace)
        // The configuration it creates turns `todo` off.
        showRules(["colon", "todo"])
        defer { ViewHosting.expel() }
        await Task.yield()
        #expect(enabledRules == ["colon", "todo"])

        try container.workspaceManager.createDefaultConfigFile()
        await waitUntilEnabled(["colon"])
    }
}
