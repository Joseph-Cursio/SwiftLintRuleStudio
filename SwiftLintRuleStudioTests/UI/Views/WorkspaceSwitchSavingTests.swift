//
//  WorkspaceSwitchSavingTests.swift
//  SwiftLintRuleStudioTests
//
//  After another workspace is opened, what is on screen changes that one and not the last
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

/// Records which configurations' backups are listed.
private final class BackupListingStub: ConfigVersionHistoryServiceProtocol {
    private(set) var listed: [URL] = []

    func listBackups(for configPath: URL) -> [ConfigBackup] {
        listed.append(configPath)
        return []
    }

    func loadBackup(_: ConfigBackup) throws -> String { "" }
    func restoreBackup(_: ConfigBackup, to _: URL) throws { /* Nothing is restored here. */ }
    func diffBetween(
        _: ConfigBackup, _: ConfigBackup, of _: URL
    ) throws -> YAMLConfigurationEngine.ConfigDiff {
        YAMLConfigurationEngine.ConfigDiff(addedRules: [], removedRules: [], modifiedRules: [], before: "", after: "")
    }

    func pruneOldBackups(for _: URL, keepCount _: Int) throws { /* There are none. */ }
    func legacyBackupCount(for _: URL) -> Int { 0 }
    func moveLegacyBackups(for _: URL) throws -> Int { 0 }
    func backupsFolder(for _: URL) -> URL? { nil }
}

/// Records what the checked configurations exclude, which tells them apart.
private final class CheckedConfigStub: VersionCompatibilityCheckerProtocol {
    private(set) var checked: [[String]?] = []

    func checkCompatibility(
        config: YAMLConfigurationEngine.YAMLConfig, swiftLintVersion: String
    ) -> CompatibilityReport {
        checked.append(config.excluded)
        return VersionCompatibilityChecker().checkCompatibility(config: config, swiftLintVersion: swiftLintVersion)
    }
}

@Observable
@MainActor
private final class OpenRule {
    var identifier: String? = "force_cast"
}

/// The Rules screen with a rule open that a test can close.
private struct RulesScreen: View {
    let registry: RuleRegistry
    @Bindable var selection: OpenRule

    var body: some View {
        RuleBrowserView(ruleRegistry: registry, selectedRuleId: $selection.identifier)
    }
}

// One at a time: views are hosted by the name of the test, which its cases share.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class WorkspaceSwitchSavingTests {
    private static let firstYAML = "excluded: [OnlyInFirst]\n"
    private static let secondYAML = "excluded: [OnlyInSecond]\ndisabled_rules: [force_cast]\n"

    private let container = DependencyContainer.createForTesting()
    private let first: URL
    private let second: URL
    private let rule = Rule(
        id: "force_cast", name: "Force Cast", description: "", category: .style, isOptIn: false, isEnabled: true,
        markdownDocumentation: "Avoid it"
    )
    private let otherRule = Rule(
        id: "todo", name: "Todo", description: "", category: .lint, isOptIn: false, isEnabled: true
    )

    init() throws {
        first = try Self.makeWorkspace(Self.firstYAML)
        second = try Self.makeWorkspace(Self.secondYAML)
        container.ruleRegistry.setRulesForTesting([rule])
        try container.workspaceManager.openWorkspace(at: first)
    }

    deinit {
        [first, second].forEach { try? FileManager.default.removeItem(at: $0) }
    }

    private static func makeWorkspace(_ yaml: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("WorkspaceSwitchSaving-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "let value = 1\n".write(to: folder.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try yaml.write(to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)
        return folder
    }

    private func config(of folder: URL) throws -> YAMLConfigurationEngine.YAMLConfig {
        try YAMLConfigurationEngine.loadConfig(at: folder.appendingPathComponent(".swiftlint.yml"))
    }

    private func text(of folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(".swiftlint.yml"), encoding: .utf8)
    }

    private func wait(until condition: () -> Bool) async {
        while !condition(), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    /// `function` is the test, whose name `ViewHosting.expel()` goes by.
    private func host(_ view: some View, function: String = #function) {
        ViewHosting.host(
            view: view
                .environment(\.ruleRegistry, container.ruleRegistry)
                .environment(\.dependencies, container),
            function: function
        )
    }

    // MARK: - The preview

    @Test("a previewed change is saved to the configuration it was made for")
    func previewKeepsItsFile() throws {
        let browser = RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
        browser.toggleRule(rule, yamlEngine: YAMLConfigurationEngine(
            configPath: first.appendingPathComponent(".swiftlint.yml")
        ))
        #expect(browser.unsavedChange != nil)
        try container.workspaceManager.openWorkspace(at: second)

        try browser.saveUnsavedChange()
        #expect(browser.unsavedChange == nil)
        #expect(try config(of: first).disabledRules == ["force_cast"])
        #expect(try text(of: second) == Self.secondYAML)
    }

    @Test("opening another workspace asks about the preview and the pane, and does as answered", arguments: [
        UnsavedChanges.Answer.save, .discard, .cancel,
    ])
    func asksAboutBoth(answer: UnsavedChanges.Answer) async throws {
        let browser = RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
        let unsaved = container.workspaceManager.unsavedChanges
        var asked: [[String]] = []
        unsaved.ask = { changes, _, _ in
            asked.append(changes)
            return answer
        }
        browser.isMultiSelectMode = true
        host(RuleBrowserView(viewModel: browser))
        defer { ViewHosting.expel() }
        let engine = YAMLConfigurationEngine(configPath: first.appendingPathComponent(".swiftlint.yml"))
        let pane = RuleDetailViewModel(rule: rule, yamlEngine: engine)
        try pane.loadConfiguration()
        pane.updateSeverity(.error)
        unsaved.watch(pane)
        browser.toggleRule(otherRule, yamlEngine: engine)

        // The screen's own `onAppear` has the preview asked about, and first.
        await wait { unsaved.holders.first === browser }
        try container.workspaceManager.openWorkspace(at: second)
        #expect(asked == [["the change being previewed", "Force Cast"]])
        #expect(container.workspaceManager.currentWorkspace?.path == (answer == .cancel ? first : second))
        #expect((browser.bulkDiff == nil) == (answer != .cancel))
        #expect((pane.pendingChanges == nil) == (answer != .cancel))
        if answer == .save { #expect(!browser.isMultiSelectMode) }
        #expect(try text(of: second) == Self.secondYAML)
        if answer == .save {
            #expect(try config(of: first).rules["force_cast"]?.severity == .error)
            #expect(try config(of: first).disabledRules == ["todo"])
            #expect(try config(of: first).excluded == ["OnlyInFirst"])
        } else {
            #expect(try text(of: first) == Self.firstYAML)
        }
    }

    @Test("a preview that turns the open rule off is saved, and the rule's edited settings keep the workspace open")
    func previewTurnsOffTheEditedRule() throws {
        let unsaved = container.workspaceManager.unsavedChanges
        unsaved.ask = { _, _, _ in .save }
        var failures: [any Error] = []
        unsaved.showFailure = { error, _ in failures.append(error) }
        let engine = YAMLConfigurationEngine(configPath: first.appendingPathComponent(".swiftlint.yml"))
        let browser = RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
        let pane = RuleDetailViewModel(rule: rule, yamlEngine: engine)
        try pane.loadConfiguration()
        pane.updateSeverity(.error)
        browser.toggleRule(rule, yamlEngine: engine)
        unsaved.watch(browser, saved: .first)
        unsaved.watch(pane)

        try container.workspaceManager.openWorkspace(at: second)
        #expect(failures.count == 1)
        #expect(container.workspaceManager.currentWorkspace?.path == first)
        #expect(try config(of: first).disabledRules == ["force_cast"])
        #expect(pane.pendingChanges != nil)
    }

    // MARK: - The open rule's pane

    /// The model of the pane on screen.
    private var shownPane: RuleDetailViewModel? {
        container.workspaceManager.unsavedChanges.holders.lazy.compactMap { $0 as? RuleDetailViewModel }.last
    }

    @Test("a rule's edits are asked about while it is open and after it is closed, until they are discarded")
    func paneIsWatchedUntilDiscarded() async throws {
        var asked: [[String]] = []
        container.workspaceManager.unsavedChanges.ask = { changes, _, _ in
            asked.append(changes)
            return .cancel
        }
        let selection = OpenRule()
        host(RulesScreen(registry: container.ruleRegistry, selection: selection))
        defer { ViewHosting.expel() }
        await wait { shownPane?.yamlEngine != nil }
        let pane = try #require(shownPane)
        pane.updateSeverity(.error)
        try container.workspaceManager.openWorkspace(at: second)
        #expect(asked == [["Force Cast"]])
        #expect(container.workspaceManager.currentWorkspace?.path == first)

        selection.identifier = nil
        await wait { container.workspaceManager.unsavedChanges.keptHolders.contains { $0 === pane } }
        try container.workspaceManager.openWorkspace(at: second)
        #expect(asked == [["Force Cast"], ["Force Cast"]])
        #expect(container.workspaceManager.currentWorkspace?.path == first)

        pane.cancelChanges()
        try container.workspaceManager.openWorkspace(at: second)
        #expect(asked.count == 2)
        #expect(container.workspaceManager.currentWorkspace?.path == second)
    }

    @Test("the open rule's pane shows and saves the workspace opened after it")
    func paneFollowsTheWorkspace() async throws {
        host(RuleBrowserView(ruleRegistry: container.ruleRegistry, selectedRuleId: .constant("force_cast")))
        defer { ViewHosting.expel() }
        await wait { shownPane?.yamlEngine != nil }
        #expect(shownPane?.isEnabled == true)

        try container.workspaceManager.openWorkspace(at: second)
        await wait { shownPane?.isEnabled == false }

        let pane = try #require(shownPane)
        pane.updateEnabled(true)
        try pane.saveConfiguration()
        #expect(try config(of: second).disabledRules?.contains("force_cast") != true)
        #expect(try config(of: second).excluded == ["OnlyInSecond"])
        #expect(try text(of: first) == Self.firstYAML)
    }

    // MARK: - The other screens that save

    private func showSection(
        _ section: AppSection,
        in dependencies: DependencyContainer,
        function: String = #function
    ) {
        ViewHosting.host(
            view: SectionDetailView(
                selection: .constant(section),
                searchText: .constant(""),
                selectedRuleId: .constant(nil),
                ruleBrowserViewModel: nil
            )
            .environment(\.ruleRegistry, container.ruleRegistry)
            .environment(\.dependencies, dependencies),
            function: function
        )
    }

    /// The test's container with these services instead of its own.
    private func dependencies(
        history: ConfigVersionHistoryServiceProtocol? = nil,
        checker: VersionCompatibilityCheckerProtocol? = nil
    ) -> DependencyContainer {
        DependencyContainer(
            swiftLintCLI: FixedVersionCLI(version: "0.63.0"),
            ruleRegistry: container.ruleRegistry,
            cacheManager: container.cacheManager,
            violationStorage: container.violationStorage,
            workspaceManager: container.workspaceManager,
            onboardingManager: container.onboardingManager,
            configVersionHistoryService: history,
            versionCompatibilityChecker: checker,
            userDefaults: container.workspaceManager.userDefaults
        )
    }

    @Test("Version History lists the backups of the workspace opened after it")
    func versionHistoryFollowsTheWorkspace() async throws {
        let history = BackupListingStub()
        showSection(.versionHistory, in: dependencies(history: history))
        defer { ViewHosting.expel() }
        let paths = [first, second].map { $0.appendingPathComponent(".swiftlint.yml") }
        await wait { history.listed.last == paths[0] }
        try container.workspaceManager.openWorkspace(at: second)
        await wait { history.listed.last == paths[1] }
    }

    @Test("Version Check checks the workspace opened after it")
    func versionCheckFollowsTheWorkspace() async throws {
        let checker = CheckedConfigStub()
        showSection(.versionCheck, in: dependencies(checker: checker))
        defer { ViewHosting.expel() }
        await wait { checker.checked.last == ["OnlyInFirst"] }
        try container.workspaceManager.openWorkspace(at: second)
        await wait { checker.checked.last == ["OnlyInSecond"] }
    }

    @Test("Import, Template Library and Migration Assistant are replaced when another workspace opens", arguments: [
        AppSection.importConfig, .templateLibrary, .migration,
    ])
    func screensAreReplaced(section: AppSection) async throws {
        showSection(section, in: container)
        defer { ViewHosting.expel() }
        let unsaved = container.workspaceManager.unsavedChanges
        await wait { unsaved.holders.count == 1 }
        let holder = try #require(unsaved.holders.first)
        try container.workspaceManager.openWorkspace(at: second)
        await wait { unsaved.holders.count == 1 && unsaved.holders.first !== holder }
    }

    @Test("a template is saved before the open rule's settings, which would be lost under it")
    func templateIsSavedFirst() async throws {
        let configPath = first.appendingPathComponent(".swiftlint.yml")
        let unsaved = container.workspaceManager.unsavedChanges
        unsaved.ask = { _, _, _ in .save }
        let pane = RuleDetailViewModel(rule: rule, yamlEngine: YAMLConfigurationEngine(configPath: configPath))
        try pane.loadConfiguration()
        pane.updateSeverity(.error)
        unsaved.watch(pane)
        showSection(.templateLibrary, in: container)
        defer { ViewHosting.expel() }
        await wait { unsaved.holders.contains { $0 is TemplateLibraryViewModel } }
        let library = try #require(unsaved.holders.lazy.compactMap { $0 as? TemplateLibraryViewModel }.first)
        library.preview(BuiltInTemplates.packageLenient)

        try container.workspaceManager.openWorkspace(at: second)
        #expect(container.workspaceManager.currentWorkspace?.path == second)
        let saved = try config(of: first)
        #expect(saved.disabledRules == ["line_length", "todo"])
        #expect(saved.rules["force_cast"]?.severity == .error)
    }
}
