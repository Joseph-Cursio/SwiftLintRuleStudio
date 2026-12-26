//
//  ConfigMapViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for ConfigMapViewModel — discovering the config tree and resolving the
//  selected folder's effective config. Uses a real temp workspace (the Core
//  engines are fast and deterministic).
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct ConfigMapViewModelTests {

    // MARK: - Helpers

    private func makeWorkspace() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigMapVMTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @discardableResult
    private func writeConfig(_ content: String, at relativeDirectory: String, in root: URL) throws -> URL {
        let directory = relativeDirectory.isEmpty
            ? root
            : root.appendingPathComponent(relativeDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let configPath = directory.appendingPathComponent(".swiftlint.yml")
        try content.write(to: configPath, atomically: true, encoding: .utf8)
        return configPath
    }

    private static func kinds(standard: [String] = [], optIn: [String] = []) -> RuleKinds {
        func rule(_ identifier: String, isOptIn: Bool) -> Rule {
            Rule(id: identifier, name: identifier, description: "", category: .lint, isOptIn: isOptIn)
        }
        return RuleKinds(standard.map { rule($0, isOptIn: false) } + optIn.map { rule($0, isOptIn: true) })
    }

    private func cleanup(_ root: URL) {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeLayeredWorkspace() throws -> URL {
        let root = try makeWorkspace()
        try writeConfig("opt_in_rules:\n  - force_unwrapping\n", at: "", in: root)
        try writeConfig("disabled_rules:\n  - force_try\n  - force_unwrapping\n", at: "Tests", in: root)
        return root
    }

    // MARK: - Tests

    @Test("load discovers the tree and auto-selects the root config")
    func testLoadSelectsRoot() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }

        let viewModel = ConfigMapViewModel(workspacePath: root)
        viewModel.load()

        #expect(viewModel.hasWorkspace)
        #expect(viewModel.treeRows.map(\.displayName) == ["root", "Tests"])
        #expect(viewModel.selectedRowID == viewModel.treeRows.first?.id)
        #expect(viewModel.resolvedDisplay?.targetLabel == "root")
    }

    @Test("selecting a nested config resolves its effective config")
    func testSelectNestedConfig() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }

        let viewModel = ConfigMapViewModel(workspacePath: root)
        viewModel.load()

        let testsRow = try #require(viewModel.treeRows.first { $0.displayName == "Tests" })
        viewModel.select(rowID: testsRow.id)

        let display = try #require(viewModel.resolvedDisplay)
        #expect(display.targetLabel == "Tests")
        #expect(display.layerChainLabels == ["root", "Tests"])
        let forceUnwrapping = display.ruleRows.first { $0.id == "force_unwrapping" }
        #expect(forceUnwrapping?.state == "off (disabled)")
        #expect(forceUnwrapping?.setBy == "Tests")
    }

    @Test("a refresh keeps the folder on show, until its config is gone")
    func testRefreshKeepsFolder() throws {
        let root = try makeLayeredWorkspace()
        defer { cleanup(root) }
        let viewModel = ConfigMapViewModel(workspacePath: root)
        viewModel.load()
        let testsRow = try #require(viewModel.treeRows.first { $0.displayName == "Tests" })
        viewModel.select(rowID: testsRow.id)

        try writeConfig("disabled_rules:\n  - todo\n", at: "Tests", in: root)
        try writeConfig("disabled_rules:\n  - todo\n", at: "Added", in: root)
        viewModel.refresh()
        #expect(viewModel.treeRows.map(\.displayName) == ["root", "Added", "Tests"])
        #expect(viewModel.selectedRowID == testsRow.id)
        #expect(viewModel.resolvedDisplay?.targetLabel == "Tests")
        #expect(viewModel.resolvedDisplay?.ruleRows.contains { $0.id == "todo" } == true)

        try FileManager.default.removeItem(at: root.appendingPathComponent("Tests"))
        viewModel.refresh()
        #expect(viewModel.treeRows.map(\.displayName) == ["root", "Added"])
        #expect(viewModel.selectedRowID == viewModel.treeRows.first?.id)
        #expect(viewModel.resolvedDisplay?.targetLabel == "root")
    }

    @Test("rules that finish loading after the map opens change the selected folder's settings")
    func testRulesLoadedLater() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("disabled_rules: [empty_count]\n", at: "", in: root)
        try writeConfig(
            "opt_in_rules: [all]\ncustom_rules:\n  force_cast:\n    regex: cast\n",
            at: "Sub",
            in: root
        )

        let viewModel = ConfigMapViewModel(workspacePath: root)
        viewModel.load()
        let subRow = try #require(viewModel.treeRows.first { $0.displayName == "Sub" })
        viewModel.select(rowID: subRow.id)
        #expect(viewModel.resolvedDisplay?.unknownRulesNotice != nil)
        #expect(viewModel.conflicts.isEmpty)

        viewModel.update(ruleKinds: Self.kinds(standard: ["force_cast"], optIn: ["empty_count"]))

        #expect(viewModel.selectedRowID == subRow.id)
        let display = try #require(viewModel.resolvedDisplay)
        #expect(display.unknownRulesNotice == nil)
        #expect(display.ruleRows.map { "\($0.id): \($0.state), \($0.setBy)" } == ["empty_count: on (opt-in), Sub"])
        #expect(viewModel.conflicts.map(\.ruleIdentifier) == ["force_cast"])

        // With the list's selection cleared, the folder is still on show.
        viewModel.selectedRowID = nil
        viewModel.update(ruleKinds: .unknown)
        #expect(viewModel.selectedRowID == nil)
        #expect(viewModel.resolvedDisplay?.targetLabel == "Sub")
        #expect(viewModel.resolvedDisplay?.unknownRulesNotice != nil)
    }

    @Test("a custom rule shadowing a built-in is flagged on the selected config")
    func testCustomRuleConflictDetected() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(#"""
        opt_in_rules:
          - force_unwrapping
        custom_rules:
          leading_whitespace:
            name: Tabs
            regex: ^\t* +\t*\S
            severity: error
        """#, at: "", in: root)

        let viewModel = ConfigMapViewModel(
            workspacePath: root,
            ruleKinds: Self.kinds(standard: ["leading_whitespace", "force_cast"])
        )
        viewModel.load()

        #expect(viewModel.conflicts.map(\.ruleIdentifier) == ["leading_whitespace"])
    }

    @Test("no conflict when custom rule names are unique")
    func testNoCustomRuleConflict() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig(#"""
        custom_rules:
          tab_indentation:
            name: Tabs
            regex: ^\t* +\t*\S
        """#, at: "", in: root)

        let viewModel = ConfigMapViewModel(
            workspacePath: root,
            ruleKinds: Self.kinds(standard: ["leading_whitespace"])
        )
        viewModel.load()

        #expect(viewModel.conflicts.isEmpty)
    }

    @Test("configs that name each other are said to be ignored only where the backend's SwiftLint may do that")
    func testConfigsNamingEachOther() throws {
        let root = try makeWorkspace()
        defer { cleanup(root) }
        try writeConfig("child_config: one.yml\n", at: "", in: root)
        for (name, content) in [
            "one.yml": "child_config: two.yml\n",
            "two.yml": "child_config: three.yml\n",
            "three.yml": "parent_config: two.yml\n",
        ] {
            try content.write(to: root.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }

        for (mutualReferences, isNoticed) in [(MutualReferences.usedOnSomeRuns, true), (.usedOnEveryRun, false)] {
            let viewModel = ConfigMapViewModel(workspacePath: root, mutualReferences: mutualReferences)
            viewModel.load()
            let display = try #require(viewModel.resolvedDisplay)
            #expect((display.ignoredRootNotice != nil) == isNoticed)
        }
    }

    @Test("no workspace yields an empty, inert map")
    func testNoWorkspace() {
        let viewModel = ConfigMapViewModel(workspacePath: nil)
        viewModel.load()

        #expect(viewModel.hasWorkspace == false)
        #expect(viewModel.treeRows.isEmpty)
        #expect(viewModel.resolvedDisplay == nil)
    }
}
