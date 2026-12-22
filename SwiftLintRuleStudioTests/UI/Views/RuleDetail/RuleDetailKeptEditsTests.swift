//
//  RuleDetailKeptEditsTests.swift
//  SwiftLintRuleStudioTests
//
//  A rule's unsaved edits outlast its pane, until they are saved or discarded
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
private final class Navigation {
    var section: AppSection? = .rules
    var rule: String? = "line_length"
}

/// The main window's detail column, whose section and rule a test can change.
private struct DetailColumn: View {
    @Bindable var navigation: Navigation
    let browser: RuleBrowserViewModel

    var body: some View {
        SectionDetailView(
            selection: $navigation.section,
            searchText: .constant(""),
            selectedRuleId: $navigation.rule,
            ruleBrowserViewModel: browser
        )
    }
}

// One at a time: views are hosted by the name of the test, which its cases share, and every pane hears
// about every change.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class RuleDetailKeptEditsTests {
    private static let yaml = "line_length:\n  warning: 100\n"

    private let container = DependencyContainer.createForTesting()
    private let folder: URL
    private let otherFolder: URL
    private let navigation = Navigation()
    private let lineLength = Rule(
        id: "line_length", name: "Line Length", description: "", category: .metrics, isOptIn: false,
        parameters: [
            RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120), description: nil),
        ],
        isEnabled: true,
        markdownDocumentation: "Keep lines short"
    )
    private let todo = Rule(
        id: "todo", name: "Todo", description: "", category: .lint, isOptIn: false, isEnabled: true,
        markdownDocumentation: "Resolve them"
    )

    init() throws {
        folder = try Self.makeWorkspace(Self.yaml)
        otherFolder = try Self.makeWorkspace("line_length:\n  warning: 70\n")
        container.ruleRegistry.setRulesForTesting([lineLength, todo])
        try container.workspaceManager.openWorkspace(at: folder)
    }

    deinit {
        [folder, otherFolder].forEach { try? FileManager.default.removeItem(at: $0) }
    }

    private static func makeWorkspace(_ configuration: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuleDetailKeptEdits-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try "let value = 1\n".write(to: root.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try configuration.write(to: root.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        return root
    }

    private func savedWarning(in workspace: URL) throws -> AnyCodable? {
        let config = try YAMLConfigurationEngine.loadConfig(at: workspace.appendingPathComponent(".swiftlint.yml"))
        return config.rules["line_length"]?.parameters?["warning"]
    }

    private var unsavedChanges: UnsavedChanges { container.workspaceManager.unsavedChanges }

    private func wait(until condition: () -> Bool) async {
        while !condition(), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    /// Shows the detail column. `function` is the test, whose name `ViewHosting.expel()` goes by.
    private func showColumn(function: String = #function) {
        ViewHosting.host(
            view: DetailColumn(
                navigation: navigation, browser: RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
            )
            .environment(\.ruleRegistry, container.ruleRegistry)
            .environment(\.dependencies, container),
            function: function
        )
    }

    /// The models of the rules that are open or have edits.
    private var details: [RuleDetailViewModel] {
        unsavedChanges.holders.compactMap { $0 as? RuleDetailViewModel }
    }

    /// The model of `rule`'s pane, once it is on screen and has read the file.
    private func pane(of rule: String) async throws -> RuleDetailViewModel {
        func shown() -> RuleDetailViewModel? {
            details.first { $0.rule.id == rule && $0.yamlEngine != nil }
        }
        await wait { shown() != nil }
        return try #require(shown())
    }

    /// Edits `line_length`, then leaves it for `todo`.
    private func editAndSelectAnotherRule() async throws {
        try await pane(of: "line_length").updateParameter("warning", value: AnyCodable(90))
        navigation.rule = "todo"
        _ = try await pane(of: "todo")
        // Long enough for the pane left behind to go.
        try await Task.sleep(for: .milliseconds(200))
    }

    // MARK: - Leaving the rule

    @Test("a rule's edits are still there, and can be saved, after another rule was selected")
    func editsOutlastTheSelection() async throws {
        showColumn()
        defer { ViewHosting.expel() }
        try await editAndSelectAnotherRule()

        navigation.rule = "line_length"
        // Not kept for its edits any more, as the pane shows it.
        await wait { self.unsavedChanges.keptHolders.isEmpty }
        let pane = try await pane(of: "line_length")
        #expect(pane.parameterValues == ["warning": AnyCodable(90)])
        #expect(pane.pendingChanges != nil)
        #expect(try savedWarning(in: folder) == AnyCodable(100))
        try pane.saveConfiguration()
        #expect(try savedWarning(in: folder) == AnyCodable(90))
    }

    @Test("a rule's edits are still there after another screen was shown")
    func editsOutlastTheScreen() async throws {
        showColumn()
        defer { ViewHosting.expel() }
        try await pane(of: "line_length").updateParameter("warning", value: AnyCodable(90))
        navigation.section = nil
        await wait { self.unsavedChanges.keptHolders.count == 1 }

        navigation.section = .rules
        await wait { self.unsavedChanges.keptHolders.isEmpty }
        let pane = try await pane(of: "line_length")
        #expect(pane.parameterValues == ["warning": AnyCodable(90)])
        #expect(pane.pendingChanges != nil)
    }

    @Test("opening another workspace asks about the edits of a rule that isn't open any more")
    func closedRuleIsAskedAbout() async throws {
        var asked: [[String]] = []
        unsavedChanges.ask = { changes, _, _ in
            asked.append(changes)
            return .save
        }
        showColumn()
        defer { ViewHosting.expel() }
        try await editAndSelectAnotherRule()
        try container.workspaceManager.openWorkspace(at: otherFolder)
        #expect(asked == [["Line Length"]])
        #expect(try savedWarning(in: folder) == AnyCodable(90))
        #expect(try savedWarning(in: otherFolder) == AnyCodable(70))

        // The other workspace's pane has its own setting, and nothing to save.
        navigation.rule = "line_length"
        await wait { self.details.contains { $0.parameterValues == ["warning": AnyCodable(70)] } }
        #expect(details.allSatisfy { $0.pendingChanges == nil })
        #expect(unsavedChanges.keptHolders.isEmpty)
    }

    @Test("a rule without edits isn't kept, nor one whose edits were discarded")
    func onlyEditsAreKept() async throws {
        showColumn()
        defer { ViewHosting.expel() }
        _ = try await pane(of: "line_length")
        navigation.rule = "todo"
        await wait { self.details.map(\.rule.id) == ["todo"] }

        navigation.rule = "line_length"
        try await editAndSelectAnotherRule()
        #expect(unsavedChanges.keptHolders.count == 1)
        navigation.rule = "line_length"
        let edited = try await pane(of: "line_length")
        await wait { self.unsavedChanges.keptHolders.isEmpty }
        edited.cancelChanges()
        navigation.rule = "todo"
        await wait { self.details.map(\.rule.id) == ["todo"] }
    }

    @Test("edits are kept for each of several rules")
    func severalRulesAreKept() async throws {
        showColumn()
        defer { ViewHosting.expel() }
        try await editAndSelectAnotherRule()
        try await pane(of: "todo").updateEnabled(false)
        navigation.rule = nil
        await wait { self.unsavedChanges.keptHolders.count == 2 }
        #expect(unsavedChanges.hasEdits(toRule: "line_length"))
        #expect(unsavedChanges.hasEdits(toRule: "todo"))
        #expect(!unsavedChanges.hasEdits(toRule: "colon"))

        navigation.rule = "todo"
        await wait { self.unsavedChanges.keptHolders.count == 1 }
        let shown = try await pane(of: "todo")
        #expect(!shown.isEnabled)
        try shown.saveConfiguration()
        #expect(!unsavedChanges.hasEdits(toRule: "todo"))
        #expect(unsavedChanges.hasEdits(toRule: "line_length"))
        #expect(try savedWarning(in: folder) == AnyCodable(100))
    }

    @Test("a rule's edits are saved after an import previewed since, which would undo them")
    func editsAreSavedAfterAnImport() async throws {
        showColumn()
        defer { ViewHosting.expel() }
        try await pane(of: "line_length").updateParameter("warning", value: AnyCodable(90))
        navigation.section = .importConfig
        await wait { self.unsavedChanges.holders.contains { $0 is ConfigImportViewModel } }
        await wait { self.unsavedChanges.keptHolders.count == 1 }
        #expect(unsavedChanges.holders.last is RuleDetailViewModel)
    }

    @Test("with only_rules, its one rule can be swapped for another in either order")
    func swapOfTheOnlyRule() async throws {
        try "only_rules: [line_length]\n".write(
            to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        unsavedChanges.ask = { _, _, _ in .save }
        showColumn()
        defer { ViewHosting.expel() }
        try await pane(of: "line_length").updateEnabled(false)
        navigation.rule = "todo"
        try await pane(of: "todo").updateEnabled(true)
        #expect(UnsavedChangesAlert.replyToQuitting(container.workspaceManager) == .terminateNow)
        let config = try YAMLConfigurationEngine.loadConfig(at: folder.appendingPathComponent(".swiftlint.yml"))
        #expect(config.onlyRules == ["todo"])
    }

    // MARK: - Changes made elsewhere

    /// The whole main window, whose content follows changes to the configuration on every screen.
    private func showWindow(function: String = #function) {
        container.onboardingManager.hasCompletedOnboarding = true
        ViewHosting.host(
            view: ContentView(initialSelection: nil)
                .environment(\.ruleRegistry, container.ruleRegistry)
                .environment(\.dependencies, container),
            function: function
        )
    }

    @Test("a kept edit goes once the file has it, and stays on top of any other change", arguments: [90, 80])
    func keptEditsFollowTheFile(savedElsewhere: Int) async throws {
        let model = unsavedChanges.ruleDetail(of: lineLength, in: folder)
        model.yamlEngine = YAMLConfigurationEngine(configPath: folder.appendingPathComponent(".swiftlint.yml"))
        try model.loadConfiguration()
        unsavedChanges.watch(model)
        model.updateParameter("warning", value: AnyCodable(90))
        unsavedChanges.unwatch(model, keepingChange: true)
        showWindow()
        defer { ViewHosting.expel() }
        // Its `onAppear` is over by then, and it hears of changes.
        try await Task.sleep(for: .milliseconds(200))

        try "line_length:\n  warning: \(savedElsewhere)\n  error: 300\n".write(
            to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        NotificationCenter.default.post(name: .configurationDidRestore, object: nil)
        // Checked at once: a change saved by a test running alongside would be followed too.
        #expect(model.parameterValues == ["warning": AnyCodable(90), "error": AnyCodable(300)])
        #expect(unsavedChanges.hasEdits(toRule: "line_length") == (savedElsewhere != 90))
    }

    // MARK: - Two windows

    @Test("a rule open in two windows has one set of edits, asked about until both have closed it")
    func windowsShareTheEdits() {
        let first = unsavedChanges.ruleDetail(of: lineLength, in: folder)
        unsavedChanges.watch(first)
        let second = unsavedChanges.ruleDetail(of: lineLength, in: folder)
        #expect(first === second)
        #expect(unsavedChanges.ruleDetail(of: todo, in: folder) !== first)
        #expect(unsavedChanges.ruleDetail(of: lineLength, in: otherFolder) !== first)
        unsavedChanges.watch(second)

        unsavedChanges.unwatch(first, keepingChange: true)
        first.updateParameter("warning", value: AnyCodable(90))
        #expect(unsavedChanges.hasEdits(toRule: "line_length"))
        #expect(unsavedChanges.keptHolders.isEmpty)
        unsavedChanges.unwatch(second, keepingChange: true)
        #expect(unsavedChanges.keptHolders.count == 1)
    }

    // MARK: - Quitting

    @Test("quitting asks about unsaved edits, and goes by the answer", arguments: [
        UnsavedChanges.Answer.save, .discard, .cancel,
    ])
    func quittingAsks(answer: UnsavedChanges.Answer) async throws {
        var asked: [UnsavedChanges.Departure] = []
        unsavedChanges.ask = { _, _, departure in
            asked.append(departure)
            return answer
        }
        #expect(UnsavedChangesAlert.replyToQuitting(container.workspaceManager) == .terminateNow)
        #expect(asked.isEmpty)
        showColumn()
        defer { ViewHosting.expel() }
        try await editAndSelectAnotherRule()

        let reply = UnsavedChangesAlert.replyToQuitting(container.workspaceManager)
        #expect(asked == [.quitting])
        #expect(reply == (answer == .cancel ? .terminateCancel : .terminateNow))
        #expect(try savedWarning(in: folder) == AnyCodable(answer == .save ? 90 : 100))
        #expect(unsavedChanges.hasEdits(toRule: "line_length") == (answer == .cancel))
    }
}
