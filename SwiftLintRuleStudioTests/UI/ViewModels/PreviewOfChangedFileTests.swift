//
//  PreviewOfChangedFileTests.swift
//  SwiftLintRuleStudioTests
//
//  Saving a previewed change after the file was edited in another app (issue #245)
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct PreviewOfChangedFileTests {
    enum Change: CaseIterable {
        case enable, disable, severity, repair

        /// A file the change does something to.
        var original: String {
            switch self {
            case .enable: "disabled_rules:\n  - force_cast\n  - todo\n"
            case .disable, .severity: "disabled_rules:\n  - todo\n"
            case .repair: "only_rules:\n  - force_cast\nopt_in_rules:\n  - empty_count\n"
            }
        }

        /// The file once the change is saved to ``original``.
        var saved: String {
            switch self {
            case .enable: "disabled_rules:\n  - todo\n"
            case .disable: "disabled_rules:\n  - todo\n  - force_cast\n"
            case .severity: "disabled_rules:\n  - todo\nforce_cast:\n  severity: error\n"
            case .repair: "only_rules:\n  - force_cast\n  - empty_count\n"
            }
        }
    }

    private static let otherEdit = "excluded:\n  - Pods\n"

    /// The view model with its preview on screen.
    private func holder(of change: Change, configPath: URL) -> any UnsavedChangeHolder {
        if change == .repair {
            let model = RuleListsFixViewModel(configPath: configPath)
            model.prepareFix()
            return model
        }
        let container = DependencyContainer.createForTesting()
        container.ruleRegistry.setRulesForTesting(["force_cast", "todo"].map { identifier in
            Rule(
                id: identifier, name: identifier, description: "", category: .lint, isOptIn: false,
                isEnabled: identifier == "force_cast"
            )
        })
        let model = RuleBrowserViewModel(ruleRegistry: container.ruleRegistry)
        let engine = YAMLConfigurationEngine(configPath: configPath)
        model.selectedRuleIds = ["force_cast"]
        switch change {
        case .enable: model.enableSelectedRules(yamlEngine: engine)
        case .disable: model.disableSelectedRules(yamlEngine: engine)
        case .severity, .repair: model.setSeverityForSelected(.error, yamlEngine: engine)
        }
        // The selection can change under the preview.
        model.selectedRuleIds = ["todo"]
        return model
    }

    private func diff(of holder: any UnsavedChangeHolder) -> YAMLConfigurationEngine.ConfigDiff? {
        (holder as? RuleBrowserViewModel)?.bulkDiff ?? (holder as? RuleListsFixViewModel)?.diff
    }

    private func note(of holder: any UnsavedChangeHolder) -> String? {
        (holder as? RuleBrowserViewModel)?.bulkNote ?? (holder as? RuleListsFixViewModel)?.note
    }

    private func text(at configPath: URL) throws -> String {
        try String(contentsOf: configPath, encoding: .utf8)
    }

    private func write(_ text: String, to configPath: URL) throws {
        try text.write(to: configPath, atomically: true, encoding: .utf8)
    }

    @Test("a change to a file edited since is previewed again before it is saved, and keeps the edit",
          arguments: Change.allCases)
    func editedSince(change: Change) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: change.original)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let holder = holder(of: change, configPath: configPath)
        #expect(note(of: holder) == nil)
        let edited = Self.otherEdit + change.original
        try write(edited, to: configPath)

        #expect(throws: OutdatedPreviewError.self) { try holder.saveUnsavedChange() }
        #expect(try text(at: configPath) == edited)
        #expect(diff(of: holder)?.before.contains("Pods") == true)
        #expect(diff(of: holder)?.after.contains("Pods") == true)
        #expect(note(of: holder)?.contains("changed after this preview opened") == true)

        try holder.saveUnsavedChange()
        #expect(holder.unsavedChange == nil)
        #expect(try text(at: configPath) == Self.otherEdit + change.saved)
    }

    @Test("a comment added since shows in the preview too, so that is reviewed again, and the save keeps it",
          arguments: Change.allCases)
    func commentedSince(change: Change) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: change.original)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let holder = holder(of: change, configPath: configPath)
        func commented(_ text: String) -> String { text.replacing(":\n", with: ": # Ours\n", maxReplacements: 1) }
        try write(commented(change.original), to: configPath)

        #expect(throws: OutdatedPreviewError.self) { try holder.saveUnsavedChange() }
        #expect(diff(of: holder)?.before == commented(change.original))
        #expect(diff(of: holder)?.after == commented(change.saved))
        try holder.saveUnsavedChange()
        #expect(holder.unsavedChange == nil)
        #expect(try text(at: configPath) == commented(change.saved))
    }

    @Test("a change the file has by now is done, and nothing is written", arguments: Change.allCases)
    func madeSince(change: Change) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: change.original)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let holder = holder(of: change, configPath: configPath)
        let edited = Self.otherEdit + change.saved
        try write(edited, to: configPath)

        try holder.saveUnsavedChange()
        #expect(holder.unsavedChange == nil)
        #expect(try text(at: configPath) == edited)
        #expect(ConfigBackupStore.standard.storedBackups(for: configPath).isEmpty)
    }

    @Test("a rule turned off in its own settings is turned on, and the preview shows its line go", arguments: [
        "force_cast: false\n", "force_cast:\n  enabled: false\n",
    ])
    func turnedOffInItsSettings(yaml: String) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: "reporter: json\n" + yaml)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let first = holder(of: .enable, configPath: configPath)
        #expect(diff(of: first)?.before == "reporter: json\n" + yaml)
        #expect(diff(of: first)?.after == "reporter: json\n")
        try first.saveUnsavedChange()
        #expect(try text(at: configPath) == "reporter: json\n")

        // The same, with an edit to review in between.
        try write("reporter: json\n" + yaml, to: configPath)
        let holder = holder(of: .enable, configPath: configPath)
        try write("reporter: xcode\n" + yaml, to: configPath)
        #expect(throws: OutdatedPreviewError.self) { try holder.saveUnsavedChange() }
        try holder.saveUnsavedChange()
        #expect(try text(at: configPath) == "reporter: xcode\n")
    }

    @Test("a change to a file that can't be read any more isn't saved", arguments: Change.allCases)
    func brokenSince(change: Change) throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: change.original)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let holder = holder(of: change, configPath: configPath)
        try write("only_rules: [unclosed\n", to: configPath)

        #expect(throws: (any Error).self) { try holder.saveUnsavedChange() }
        #expect(try text(at: configPath) == "only_rules: [unclosed\n")
    }

    @Test("opening another workspace doesn't save it unseen: this one stays open to review the change again")
    func openingAnotherWorkspace() throws {
        let folders = try ["excluded: [First]\n", "excluded: [Second]\n"].map { yaml in
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("PreviewOfChangedFile-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try write("let value = 1\n", to: folder.appendingPathComponent("File.swift"))
            try write(yaml, to: folder.appendingPathComponent(".swiftlint.yml"))
            return folder
        }
        defer { folders.forEach { try? FileManager.default.removeItem(at: $0) } }
        let configPath = folders[0].appendingPathComponent(".swiftlint.yml")
        let manager = DependencyContainer.createForTesting().workspaceManager
        manager.unsavedChanges.ask = { _, _, _ in .save }
        var failures: [any Error] = []
        manager.unsavedChanges.showFailure = { error, _ in failures.append(error) }
        try manager.openWorkspace(at: folders[0])
        let holder = holder(of: .disable, configPath: configPath)
        manager.unsavedChanges.watch(holder, saved: .first)
        try write("excluded: [EditedSince]\n", to: configPath)

        try manager.openWorkspace(at: folders[1])
        #expect(failures.count == 1)
        #expect(failures.first is OutdatedPreviewError)
        #expect(manager.currentWorkspace?.path == folders[0])
        #expect(try text(at: configPath) == "excluded: [EditedSince]\n")

        try manager.openWorkspace(at: folders[1])
        #expect(manager.currentWorkspace?.path == folders[1])
        let saved = try YAMLConfigurationEngine.loadConfig(at: configPath)
        #expect(saved.excluded == ["EditedSince"])
        #expect(saved.disabledRules == ["force_cast"])
    }
}
