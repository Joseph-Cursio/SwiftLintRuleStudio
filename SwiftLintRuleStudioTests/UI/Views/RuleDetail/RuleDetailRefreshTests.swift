//
//  RuleDetailRefreshTests.swift
//  SwiftLintRuleStudioTests
//
//  An open rule's pane follows changes made to the configuration elsewhere, and keeps its own edits
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

@Observable
@MainActor
private final class OpenRule {
    var identifier: String?

    init(_ identifier: String?) {
        self.identifier = identifier
    }
}

/// The Rules screen with a rule open that it can close.
private struct RulesScreen: View {
    let browser: RuleBrowserViewModel
    @Bindable var selection: OpenRule

    var body: some View {
        RuleBrowserView(viewModel: browser, selectedRuleId: $selection.identifier)
    }
}

// One at a time: views are hosted by the name of the test, which its cases share, and every pane hears
// about every change.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class RuleDetailRefreshTests {
    private static let yaml = "line_length:\n  warning: 100\n"

    private let container = DependencyContainer.createForTesting()
    private let folder: URL
    private let rule = Rule(
        id: "line_length", name: "Line Length", description: "", category: .metrics, isOptIn: false,
        parameters: [
            RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120), description: nil),
            RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200), description: nil),
        ],
        isEnabled: true,
        markdownDocumentation: "Keep lines short"
    )

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuleDetailRefresh-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "let value = 1\n".write(to: folder.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try write(Self.yaml)
        container.ruleRegistry.setRulesForTesting([rule])
        try container.workspaceManager.openWorkspace(at: folder)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private var configPath: URL { folder.appendingPathComponent(".swiftlint.yml") }

    private func write(_ yaml: String) throws {
        try yaml.write(to: configPath, atomically: true, encoding: .utf8)
    }

    private func savedConfig() throws -> YAMLConfigurationEngine.YAMLConfig {
        try YAMLConfigurationEngine.loadConfig(at: configPath)
    }

    private func savedParameters() throws -> [String: AnyCodable]? {
        try savedConfig().rules["line_length"]?.parameters
    }

    private func wait(until condition: () -> Bool) async {
        while !condition(), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    /// Shows this many panes on the rule, as windows of the Explorer edition do, and gives their models.
    /// `function` is the test, whose name `ViewHosting.expel()` goes by.
    private func showPanes(_ count: Int, function: String = #function) async -> [RuleDetailViewModel] {
        let models = (0..<count).map { _ in RuleDetailViewModel(rule: rule) }
        ViewHosting.host(
            view: HStack {
                ForEach(models.indices, id: \.self) { index in
                    RuleDetailView(rule: self.rule, viewModel: models[index])
                }
            }
            .environment(\.ruleRegistry, container.ruleRegistry)
            .environment(\.dependencies, container),
            function: function
        )
        await wait { models.allSatisfy { $0.yamlEngine != nil } }
        return models
    }

    /// Shows the Rules screen with this rule open, listing the rules that are `status`. `function` is as above.
    private func showRules(_ selection: OpenRule, status: RuleStatusFilter = .all, function: String = #function) {
        let browser = RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
        browser.selectedStatus = status
        ViewHosting.host(
            view: RulesScreen(browser: browser, selection: selection)
                .environment(\.ruleRegistry, container.ruleRegistry)
                .environment(\.dependencies, container),
            function: function
        )
    }

    private var unsavedHolders: [any UnsavedChangeHolder] {
        container.workspaceManager.unsavedChanges.holders
    }

    /// Turns the rule off as its right-click menu does.
    private func turnOffFromTheList() throws {
        let browser = RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
        let engine = YAMLConfigurationEngine(configPath: configPath)
        browser.toggleRule(rule, yamlEngine: engine)
        try browser.saveBulkChanges()
        #expect(try savedConfig().disabledRules == ["line_length"])
    }

    // MARK: - Changes made in the same window

    @Test("turning a rule off in the list turns it off in its open pane")
    func paneFollowsTheList() async throws {
        let pane = try #require(await showPanes(1).first)
        defer { ViewHosting.expel() }
        #expect(pane.isEnabled)

        try turnOffFromTheList()
        await wait { !pane.isEnabled }
        #expect(pane.pendingChanges == nil)
    }

    @Test("a setting edited before the rule was turned off in the list doesn't turn it back on")
    func editKeepsTheRuleOff() async throws {
        let pane = try #require(await showPanes(1).first)
        defer { ViewHosting.expel() }
        pane.updateParameter("warning", value: AnyCodable(90))

        try turnOffFromTheList()
        await wait { !pane.isEnabled }
        let afterTurningOff = try String(contentsOf: configPath, encoding: .utf8)
        // SwiftLint warns about settings for a rule that is off, so they can't be saved.
        #expect(throws: RuleConfigurationError.self) { try pane.saveConfiguration() }
        #expect(try String(contentsOf: configPath, encoding: .utf8) == afterTurningOff)
        #expect(pane.pendingChanges != nil)

        pane.updateEnabled(true)
        try pane.saveConfiguration()
        #expect(try savedConfig().disabledRules?.contains("line_length") != true)
        // Turning the rule off took its settings along, so the pane shows the default error level since.
        #expect(try savedParameters() == ["warning": AnyCodable(90), "error": AnyCodable(200)])
    }

    @Test("the pane reads the file again however it was changed", arguments: [
        ["bulkChange": true], ["ruleIds": ["line_length"]], ["ruleId": "colon"], ["import": true],
        ["migration": true], ["renamedRuleId": "colon"], ["ruleListsRepair": true], nil,
    ] as [[String: any Sendable]?])
    func paneFollowsEveryChange(userInfo: [String: any Sendable]?) async throws {
        let pane = try #require(await showPanes(1).first)
        defer { ViewHosting.expel() }
        try write("line_length:\n  warning: 80\n")
        // Without anything to go by, a restored backup.
        NotificationCenter.default.post(
            name: userInfo == nil ? .configurationDidRestore : .ruleConfigurationDidChange,
            object: nil,
            userInfo: userInfo
        )
        await wait { pane.parameterValues["warning"] == AnyCodable(80) }
        #expect(pane.pendingChanges == nil)
    }

    @Test("the list follows a restored backup, as the pane beside it does")
    func listFollowsRestoredBackup() async throws {
        showRules(OpenRule(nil))
        defer { ViewHosting.expel() }
        // Its `onAppear` reads the file too, and has done so once it has the preview watched.
        await wait { !self.unsavedHolders.isEmpty }
        try write("disabled_rules: [line_length]\n")
        NotificationCenter.default.post(name: .configurationDidRestore, object: nil)
        // Checked at once: a change saved by a test running alongside would have the list read the file too.
        #expect(container.ruleRegistry.getRule(id: "line_length")?.isEnabled == false)
    }

    @Test("an edited rule stays open when a change made elsewhere filters it out of the list", arguments: [true, false])
    func editedRuleOutlastsTheFilter(isEdited: Bool) async throws {
        let selection = OpenRule("line_length")
        showRules(selection, status: .enabled)
        defer { ViewHosting.expel() }
        await wait { self.unsavedHolders.contains { ($0 as? RuleDetailViewModel)?.yamlEngine != nil } }
        let pane = try #require(unsavedHolders.lazy.compactMap { $0 as? RuleDetailViewModel }.first)
        if isEdited { pane.updateParameter("warning", value: AnyCodable(90)) }

        try turnOffFromTheList()
        await wait { self.container.ruleRegistry.getRule(id: "line_length")?.isEnabled == false }
        guard isEdited else {
            await wait { selection.identifier == nil }
            return
        }
        await wait { !pane.isEnabled }
        // Long enough for the list to have filtered the rule out, which clears the selection of one not edited.
        try await Task.sleep(for: .milliseconds(500))
        #expect(selection.identifier == "line_length")
        #expect(unsavedHolders.contains { $0 === pane })
        #expect(pane.parameterValues == ["warning": AnyCodable(90)])
    }

    @Test("the pane follows the default configuration when it is created")
    func paneFollowsTheDefaultConfiguration() async throws {
        try FileManager.default.removeItem(at: configPath)
        container.workspaceManager.checkConfigFileExists()
        let pane = try #require(await showPanes(1).first)
        defer { ViewHosting.expel() }
        #expect(pane.parameterValues.isEmpty)
        try container.workspaceManager.createDefaultConfigFile()
        await wait { !pane.parameterValues.isEmpty }
        #expect(pane.pendingChanges == nil)
    }

    @Test("a save goes by the rule's options once they have loaded, in a pane that was open before")
    func optionsLoadLater() async throws {
        try write("reporter: json\n")
        let withoutOptions = Rule(id: rule.id, name: rule.name, description: "", category: .metrics, isOptIn: false)
        container.ruleRegistry.setRulesForTesting([withoutOptions])
        let pane = try #require(await showPanes(1).first)
        defer { ViewHosting.expel() }
        #expect(pane.rule.parameters == nil)
        container.ruleRegistry.setRulesForTesting([rule])
        await wait { pane.rule.parameters != nil }

        pane.updateParameter("warning", value: AnyCodable(150))
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["warning": AnyCodable(150), "error": AnyCodable(200)])

        var values = RuleParameterValues()
        values.setHasErrorLevel(false)
        pane.parameterValues = values.values
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["warning": AnyCodable(120)])
    }

    // MARK: - Two windows

    @Test("saving a rule in one window keeps the edits to it in another, and both are saved")
    func otherWindowKeepsItsEdits() async throws {
        let panes = await showPanes(2)
        defer { ViewHosting.expel() }
        panes[0].updateParameter("warning", value: AnyCodable(90))
        panes[1].updateParameter("error", value: AnyCodable(150))

        try panes[0].saveConfiguration()
        await wait { panes[1].parameterValues["warning"] == AnyCodable(90) }
        #expect(panes[1].parameterValues["error"] == AnyCodable(150))
        #expect(panes[1].pendingChanges != nil)

        try panes[1].saveConfiguration()
        #expect(try savedParameters() == ["warning": AnyCodable(90), "error": AnyCodable(150)])
        await wait { panes[0].parameterValues["error"] == AnyCodable(150) }
        #expect(panes.allSatisfy { $0.pendingChanges == nil })
    }

    @Test("a rule turned off in one window stays so when another saves its settings")
    func otherWindowStaysOff() async throws {
        let panes = await showPanes(2)
        defer { ViewHosting.expel() }
        panes[0].updateParameter("warning", value: AnyCodable(90))
        panes[1].updateEnabled(false)

        try panes[0].saveConfiguration()
        await wait { panes[1].parameterValues["warning"] == AnyCodable(90) }
        #expect(!panes[1].isEnabled)
        #expect(panes[1].pendingChanges?.enabled == false)

        try panes[1].saveConfiguration()
        #expect(try savedConfig().disabledRules == ["line_length"])
    }
}
