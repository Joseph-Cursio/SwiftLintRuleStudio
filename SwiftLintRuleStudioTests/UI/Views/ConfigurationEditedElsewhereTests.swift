//
//  ConfigurationEditedElsewhereTests.swift
//  SwiftLintRuleStudioTests
//
//  What is on screen follows a configuration edited in another app, once the user comes back
//

import AppKit
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

/// Keeps the rule lists of each configuration the Dashboard has a report made of.
private final class RecordingHealthAnalyzer: ConfigurationHealthAnalyzerProtocol {
    private(set) var disabledRules: [[String]?] = []

    func analyze(config: YAMLConfigurationEngine.YAMLConfig, knownRules: [Rule]) -> ConfigHealthReport {
        disabledRules.append(config.disabledRules)
        return ConfigurationHealthAnalyzer().analyze(config: config, knownRules: knownRules)
    }
}

/// Counts the configurations the app saves or restores, those of tests running alongside included.
private final class SaveCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var saves = 0
    private var observers: [any NSObjectProtocol] = []

    @MainActor
    init() {
        observers = [Notification.Name.ruleConfigurationDidChange, .configurationDidRestore].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.add()
            }
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    var count: Int { lock.withLock { saves } }

    private func add() {
        lock.withLock { saves += 1 }
    }
}

// One at a time: views are hosted by the name of the test, which its cases share.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class ConfigurationEditedElsewhereTests {
    private let analyzer = RecordingHealthAnalyzer()
    private let container: DependencyContainer
    private let folder: URL
    private let lineLength = Rule(
        id: "line_length", name: "Line Length", description: "", category: .metrics, isOptIn: false,
        parameters: [
            RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120), description: nil),
            RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200), description: nil),
        ],
        isEnabled: true,
        markdownDocumentation: "Keep lines short"
    )

    init() throws {
        let userDefaults = IsolatedUserDefaults.create(for: "ConfigurationEditedElsewhere")
        container = DependencyContainer(
            swiftLintCLI: MockSwiftLintCLIActor(),
            cacheManager: CacheManager.createForTesting(),
            violationStorage: try ViolationStorageActor(useInMemory: true),
            configurationHealthAnalyzer: analyzer,
            userDefaults: userDefaults
        )
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigurationEditedElsewhere-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "let value = 1\n".write(to: folder.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try write("line_length:\n  warning: 100\n")
        container.ruleRegistry.setRulesForTesting([lineLength])
        try container.workspaceManager.openWorkspace(at: folder)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private var configPath: URL { folder.appendingPathComponent(".swiftlint.yml") }

    private func write(_ yaml: String) throws {
        try yaml.write(to: configPath, atomically: true, encoding: .utf8)
    }

    /// The user is back from another app. Views hear of it before this returns, and most are checked right after
    /// it: a change saved by a test running alongside would have them read the file too.
    private func comeBack() {
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApplication.shared)
    }

    private func wait(until condition: () -> Bool) async {
        while !condition(), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    /// `function` is the test, whose name `ViewHosting.expel()` goes by.
    private func show(_ view: some View, function: String = #function) {
        ViewHosting.host(
            view: view
                .environment(\.ruleRegistry, container.ruleRegistry)
                .environment(\.dependencies, container),
            function: function
        )
    }

    /// Shows the Rules screen with the rule open, and gives the model of its pane once that has read the file.
    private func showRules(function: String = #function) async throws -> RuleDetailViewModel {
        show(
            RuleBrowserView(ruleRegistry: container.ruleRegistry, selectedRuleId: .constant("line_length")),
            function: function
        )
        func pane() -> RuleDetailViewModel? {
            container.workspaceManager.unsavedChanges.holders.lazy
                .compactMap { $0 as? RuleDetailViewModel }
                .first { $0.yamlEngine != nil }
        }
        await wait { pane() != nil }
        return try #require(pane())
    }

    private var isOnInTheList: Bool {
        container.ruleRegistry.rules.contains { $0.id == "line_length" && $0.isEnabled }
    }

    // MARK: - The Rules screen

    @Test("a rule turned off in another app shows as off in the list and in its open pane")
    func rulesScreenFollows() async throws {
        let pane = try await showRules()
        defer { ViewHosting.expel() }
        #expect(isOnInTheList)
        #expect(pane.isEnabled)

        try write("disabled_rules: [line_length]\n")
        comeBack()
        #expect(!isOnInTheList)
        #expect(!pane.isEnabled)
        #expect(pane.pendingChanges == nil)

        try write("line_length:\n  warning: 80\n")
        comeBack()
        #expect(isOnInTheList)
        #expect(pane.isEnabled)
        #expect(pane.parameterValues == ["warning": AnyCodable(80)])
        #expect(pane.pendingChanges == nil)
    }

    @Test("an open pane keeps its unsaved edits on top of what another app changed")
    func editsStay() async throws {
        let pane = try await showRules()
        defer { ViewHosting.expel() }
        pane.updateParameter("warning", value: AnyCodable(90))

        try write("line_length:\n  warning: 100\n  error: 300\n")
        comeBack()
        #expect(pane.parameterValues == ["warning": AnyCodable(90), "error": AnyCodable(300)])
        #expect(pane.pendingChanges != nil)

        // Not YAML for now, as halfway through an edit: the edit waits until it is again.
        try write("line_length:\n  warning: [100\n")
        comeBack()
        #expect(pane.parameterValues == ["warning": AnyCodable(90), "error": AnyCodable(300)])
        #expect(pane.pendingChanges != nil)
    }

    // MARK: - The Dashboard

    @Test("the Dashboard's report is made again from what another app saved")
    func dashboardFollows() async throws {
        show(DashboardView { _ in
            // No preset is reviewed here.
        })
        defer { ViewHosting.expel() }
        await wait { !self.analyzer.disabledRules.isEmpty }
        #expect(analyzer.disabledRules.allSatisfy { $0 == nil })

        // The report takes a moment. One that a save made alongside may have brought about doesn't count.
        let saves = SaveCounter()
        var savesBefore = 0
        var attempt = 0
        repeat {
            attempt += 1
            savesBefore = saves.count
            // Lets a report already on its way read the file as it was.
            try await Task.sleep(for: .milliseconds(20))
            let disabled = ["line_length", "attempt_\(attempt)"]
            try write("disabled_rules: [\(disabled.joined(separator: ", "))]\n")
            comeBack()
            await wait { self.analyzer.disabledRules.last == disabled }
        } while saves.count != savesBefore && !Task.isCancelled
    }

    // MARK: - The window

    @Test("on any screen, a rule's kept edits follow what another app saved, and so does the missing-file banner")
    func windowFollows() async throws {
        let unsavedChanges = container.workspaceManager.unsavedChanges
        let model = unsavedChanges.ruleDetail(of: lineLength, in: folder)
        model.yamlEngine = YAMLConfigurationEngine(configPath: configPath)
        try model.loadConfiguration()
        unsavedChanges.watch(model)
        model.updateParameter("warning", value: AnyCodable(90))
        unsavedChanges.unwatch(model, keepingChange: true)
        container.onboardingManager.hasCompletedOnboarding = true
        show(ContentView(initialSelection: nil))
        defer { ViewHosting.expel() }
        // Its `onAppear` is over by then, and it hears of the user coming back.
        try await Task.sleep(for: .milliseconds(200))

        try FileManager.default.removeItem(at: configPath)
        comeBack()
        #expect(container.workspaceManager.configFileMissing)
        #expect(unsavedChanges.hasEdits(toRule: "line_length"))

        try write("line_length:\n  warning: 90\n")
        comeBack()
        #expect(!container.workspaceManager.configFileMissing)
        #expect(!unsavedChanges.hasEdits(toRule: "line_length"))
    }
}
