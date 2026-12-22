//
//  ConfigMapViewTests.swift
//  SwiftLintRuleStudioTests
//
//  ViewInspector tests for ConfigMapView — the sparse tree + resolved inspector
//  rendered from a loaded view model.
//

import Foundation
@testable import SwiftLintRuleStudio
import SwiftLintRuleStudioCore
import SwiftUI
import Testing
import ViewInspector

/// The rules the app has loaded so far.
@Observable
@MainActor
private final class LoadedRules {
    var kinds = RuleKinds.unknown
}

private struct ConfigMapScreen: View {
    let viewModel: ConfigMapViewModel
    let rules: LoadedRules

    var body: some View {
        ConfigMapView(viewModel: viewModel, ruleKinds: rules.kinds)
    }
}

@MainActor
struct ConfigMapViewTests {

    // MARK: - Helpers

    private func makeWorkspace() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigMapViewTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try "opt_in_rules:\n  - force_unwrapping\n"
            .write(to: root.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        let testsDir = root.appendingPathComponent("Tests", isDirectory: true)
        try FileManager.default.createDirectory(at: testsDir, withIntermediateDirectories: true)
        try "disabled_rules:\n  - force_try\n"
            .write(to: testsDir.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        return root
    }

    private func texts(_ view: some View) throws -> [String] {
        ViewHosting.expel()
        ViewHosting.host(view: view)
        defer { ViewHosting.expel() }
        return try view.inspect()
            .findAll(ViewType.Text.self)
            .compactMap { try? $0.string() }
    }

    // MARK: - Tests

    @Test("renders the config tree and the auto-selected root inspector")
    func testRendersTreeAndInspector() throws {
        let root = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let viewModel = ConfigMapViewModel(workspacePath: root)
        viewModel.load()

        let rendered = try texts(ConfigMapView(viewModel: viewModel))

        // Both config-bearing folders appear as tree rows.
        #expect(rendered.contains("root"))
        #expect(rendered.contains("Tests"))
        // The inspector shows the auto-selected root's layer chain.
        #expect(rendered.contains("Layer chain: root"))
        // Each side says what it lists.
        #expect(rendered.contains("Folders with .swiftlint.yml"))
        #expect(rendered.contains("Settings in effect here"))
    }

    @Test("the map on screen takes in rules that finish loading after it opened", .timeLimit(.minutes(1)))
    func testTakesInRulesLoadedLater() async throws {
        let root = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let viewModel = ConfigMapViewModel(workspacePath: root)
        let rules = LoadedRules()
        ViewHosting.host(view: ConfigMapScreen(viewModel: viewModel, rules: rules))
        defer { ViewHosting.expel() }

        let rule = Rule(id: "todo", name: "Todo", description: "", category: .lint, isOptIn: false)
        rules.kinds = RuleKinds([rule])
        while viewModel.ruleKinds != rules.kinds, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(viewModel.ruleKinds == rules.kinds)
    }

    @Test("renders the no-configs empty state for a workspace without .swiftlint.yml")
    func testEmptyState() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigMapViewEmpty", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let viewModel = ConfigMapViewModel(workspacePath: root)
        viewModel.load()

        let rendered = try texts(ConfigMapView(viewModel: viewModel))
        #expect(rendered.contains("No SwiftLint Configs"))
    }
}
