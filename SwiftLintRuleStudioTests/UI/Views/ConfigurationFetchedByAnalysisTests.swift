//
//  ConfigurationFetchedByAnalysisTests.swift
//  SwiftLintRuleStudioTests
//
//  What is on screen follows a remote config that SwiftLint fetches while the app analyzes
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

// One at a time: views are hosted by the name of the test.
@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
final class ConfigurationFetchedByAnalysisTests {
    private static let reference = "https://example.com/team.yml"

    private let swiftLint = MockSwiftLintCLIActor()
    private let container: DependencyContainer
    private let folder: URL
    private let forceCast = Rule(
        id: "force_cast", name: "Force Cast", description: "", category: .idiomatic, isOptIn: false,
        isEnabled: true, markdownDocumentation: "Don't"
    )

    init() throws {
        container = DependencyContainer(
            swiftLintCLI: swiftLint,
            cacheManager: CacheManager.createForTesting(),
            violationStorage: try ViolationStorageActor(useInMemory: true),
            userDefaults: IsolatedUserDefaults.create(for: "ConfigurationFetchedByAnalysis")
        )
        container.onboardingManager.hasCompletedOnboarding = true
        // Under /private, as the temporary folder is, SwiftLint would still apply the project's own config.
        folder = URL.cachesDirectory
            .appendingPathComponent("ConfigurationFetchedByAnalysis-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try write("let value = 1\n", to: "File.swift")
        try write("parent_config: \(Self.reference)\n", to: ".swiftlint.yml")
        container.ruleRegistry.setRulesForTesting([forceCast])
        try container.workspaceManager.openWorkspace(at: folder)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ text: String, to path: String) throws {
        let file = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// The app analyzes, and SwiftLint fetches the remote config, which is `yaml` by now, or can't when that is nil.
    private func analyze(fetching yaml: String?) async throws {
        let copy = ConfigTreeDiscovery.remoteConfigCacheURL(for: Self.reference, in: folder)
        await swiftLint.setLintCommandHandler { _, _ in
            guard let yaml else { return Data("[]".utf8) }
            try FileManager.default.createDirectory(
                at: copy.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try yaml.write(to: copy, atomically: true, encoding: .utf8)
            return Data("[]".utf8)
        }
        let workspace = try #require(container.workspaceManager.currentWorkspace)
        _ = try await container.workspaceAnalyzer.analyze(workspace: workspace, configPath: workspace.configPath)
    }

    /// `function` is the test, whose name `ViewHosting.expel()` goes by.
    private func show(_ view: some View, function: String = #function) async throws {
        ViewHosting.host(
            view: view
                .environment(\.ruleRegistry, container.ruleRegistry)
                .environment(\.dependencies, container),
            function: function
        )
        // Its `onAppear` is over by then, and it hears of the analysis.
        try await Task.sleep(for: .milliseconds(200))
    }

    /// Not by the registry's rules: the window loads those again as it opens, and the stand-in has none.
    private var namesWarnedAbout: [String] {
        container.workspaceManager.customRuleConflicts(with: [forceCast]).map(\.ruleIdentifier)
    }

    private var isOnInTheList: Bool {
        container.ruleRegistry.rules.contains { $0.id == "force_cast" && $0.isEnabled }
    }

    @Test("the warning about a custom rule's name follows each fetch, on any screen")
    func windowFollows() async throws {
        try await show(ContentView(initialSelection: nil))
        defer { ViewHosting.expel() }
        #expect(namesWarnedAbout.isEmpty)

        try await analyze(fetching: "custom_rules: {force_cast: {regex: as}}\n")
        #expect(namesWarnedAbout == ["force_cast"])

        try await analyze(fetching: "custom_rules: {no_cast: {regex: as}}\n")
        #expect(namesWarnedAbout.isEmpty)
    }

    @Test("the warning that SwiftLint ignores the configuration follows each fetch, on any screen")
    func windowFollowsIgnoredConfiguration() async throws {
        func reason() -> String? { container.workspaceManager.ignoredConfigProblem?.explanation }
        try await show(ContentView(initialSelection: nil))
        defer { ViewHosting.expel() }
        #expect(reason() == nil)

        try await analyze(fetching: nil)
        #expect(reason()?.hasPrefix("SwiftLint couldn't fetch \(Self.reference) when it last linted") == true)

        try await analyze(fetching: "only_rules: [todo]\ndisabled_rules: [todo]\n")
        #expect(reason() == "\(Self.reference) has `only_rules` together with `opt_in_rules` or `disabled_rules`.")

        try await analyze(fetching: "disabled_rules: [todo]\n")
        #expect(reason() == nil)
    }

    @Test("a rule that the fetched config turns off shows as off in the list and in its open pane")
    func rulesScreenFollows() async throws {
        try await show(RuleBrowserView(ruleRegistry: container.ruleRegistry, selectedRuleId: .constant("force_cast")))
        defer { ViewHosting.expel() }
        func openPane() -> RuleDetailViewModel? {
            container.workspaceManager.unsavedChanges.holders.lazy
                .compactMap { $0 as? RuleDetailViewModel }
                .first { $0.yamlEngine != nil }
        }
        while openPane() == nil, !Task.isCancelled {
            try await Task.sleep(for: .milliseconds(10))
        }
        let pane = try #require(openPane())
        #expect(isOnInTheList)
        #expect(pane.isEnabled)

        try await analyze(fetching: "disabled_rules: [force_cast]\n")
        #expect(!isOnInTheList)
        #expect(!pane.isEnabled)
        #expect(pane.pendingChanges == nil)
    }

    @Test("the Config Map shows what the fetched config sets, and keeps the folder that is selected")
    func configMapFollows() async throws {
        try write("disabled_rules: [todo]\n", to: "Sub/.swiftlint.yml")
        let viewModel = ConfigMapViewModel(
            workspacePath: folder,
            ruleKinds: RuleKinds(container.ruleRegistry.rules),
            remoteConfigFetches: container.workspaceManager.remoteConfigFetches
        )
        try await show(ConfigMapView(viewModel: viewModel, ruleKinds: viewModel.ruleKinds))
        defer { ViewHosting.expel() }
        let sub = try #require(viewModel.treeRows.first { $0.displayName == "Sub" })
        viewModel.select(rowID: sub.id)
        #expect(viewModel.resolvedDisplay?.ruleRows.map(\.id) == ["todo"])

        #expect(viewModel.treeRows.map(\.isNotInEffect) == [false, false])
        try await analyze(fetching: nil)
        #expect(viewModel.treeRows.map(\.isNotInEffect) == [true, false])

        try await analyze(fetching: "disabled_rules: [force_cast]\n")
        #expect(viewModel.selectedRowID == sub.id)
        #expect(viewModel.resolvedDisplay?.ruleRows.map(\.id) == ["force_cast", "todo"])
    }
}
