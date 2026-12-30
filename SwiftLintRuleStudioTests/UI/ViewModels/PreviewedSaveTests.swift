//
//  PreviewedSaveTests.swift
//  SwiftLintRuleStudioTests
//
//  Rule Detail, Rule Audit, Version Check and Version History show a change before they save it (issue #388)
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct PreviewedSaveTests {
    enum Site: CaseIterable {
        case ruleDetail, ruleAudit, versionCheck, restore

        /// A file the change does something to, with comments that it takes along.
        static let original = """
            # Agreed with the team
            disabled_rules:
              - todo # until May
              - redundant_self_in_closure

            force_cast:
              severity: error # no exceptions

            """

        /// The file once the change is saved to ``original``.
        var saved: String {
            switch self {
            // The blank line stood above the settings that go.
            case .ruleDetail: """
                # Agreed with the team
                disabled_rules:
                  - todo # until May
                  - redundant_self_in_closure
                  - force_cast


                """

            case .ruleAudit: """
                # Agreed with the team
                disabled_rules:
                  - redundant_self_in_closure

                force_cast:
                  severity: error # no exceptions

                """

            case .versionCheck: """
                # Agreed with the team
                disabled_rules:
                  - todo # until May
                  - redundant_self

                force_cast:
                  severity: error # no exceptions

                """

            case .restore: "reporter: json # as before\n"
            }
        }
    }

    private static func rule(_ identifier: String) -> Rule {
        Rule(id: identifier, name: identifier, description: "", category: .lint, isOptIn: false, isEnabled: true)
    }

    /// A project's file, and a folder beside it.
    private func withFile(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Previewed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try write(Site.original, to: file)
        try body(file)
    }

    private func text(at file: URL) throws -> String {
        try String(contentsOf: file, encoding: .utf8)
    }

    private func write(_ text: String, to file: URL) throws {
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// The preview as the screen opens it, and whatever has to live as long as the screen.
    private func open(_ site: Site, for file: URL) throws -> (preview: ConfigChangePreview, screen: AnyObject) {
        switch site {
        case .ruleDetail:
            let model = RuleDetailViewModel(
                rule: Self.rule("force_cast"), yamlEngine: YAMLConfigurationEngine(configPath: file)
            )
            try model.loadConfiguration()
            model.updateEnabled(false)
            let preview = ConfigChangePreview(name: "")
            try preview.show(model.prepareSave)
            return (preview, model)

        case .ruleAudit:
            let model = RuleAuditModel()
            try model.preview.show {
                try RuleAuditView.prepareEnabling(
                    ["todo"], configPath: file, rules: [Self.rule("todo")], onEnabled: model.markEnabled
                )
            }
            return (model.preview, model)

        case .versionCheck:
            let model = VersionCompatibilityViewModel(
                checker: VersionCompatibilityChecker(), swiftLintCLI: UnconfiguredSwiftLintBackend(), configPath: file
            )
            model.previewRenaming(RenamedRuleInfo(
                id: "1", oldRuleId: "redundant_self_in_closure", newRuleId: "redundant_self", message: ""
            ))
            return (model.preview, model)

        case .restore:
            let backup = file.deletingLastPathComponent().appendingPathComponent("older.backup")
            try write(site.saved, to: backup)
            let model = ConfigVersionHistoryViewModel(service: ConfigVersionHistoryService(), configPath: file)
            model.previewRestore(ConfigBackup(id: "older", path: backup, timestamp: .distantPast, fileSize: 0))
            return (model.restorePreview, model)
        }
    }

    @Test("The preview shows the file, comments and all, and what the save then writes", arguments: Site.allCases)
    func showsWhatIsSaved(site: Site) throws {
        try withFile { file in
            let (preview, screen) = try open(site, for: file)
            #expect(preview.diff?.before == Site.original)
            #expect(preview.diff?.after == site.saved)
            #expect(preview.unsavedChange != nil)
            #expect(try text(at: file) == Site.original, "nothing is saved yet")

            try preview.save()
            #expect(try text(at: file) == site.saved)
            #expect(preview.diff == nil)
            withExtendedLifetime(screen) {}
        }
    }

    @Test("Cancelling the preview leaves the file alone", arguments: Site.allCases)
    func cancelling(site: Site) throws {
        try withFile { file in
            let (preview, screen) = try open(site, for: file)
            preview.cancel()
            try preview.save()
            #expect(try text(at: file) == Site.original)
            #expect(preview.unsavedChange == nil)
            if let model = screen as? RuleDetailViewModel {
                #expect(model.pendingChanges != nil, "the edit is still there")
            }
        }
    }

    @Test("A file edited since is previewed again before it is saved", arguments: Site.allCases)
    func editedSince(site: Site) throws {
        try withFile { file in
            let (preview, screen) = try open(site, for: file)
            let edit = "excluded: [Pods] # theirs\n"
            try write(edit + Site.original, to: file)

            #expect(throws: OutdatedPreviewError.self) { try preview.save() }
            #expect(try text(at: file) == edit + Site.original)
            #expect(preview.diff?.before == edit + Site.original)
            #expect(preview.note?.contains("changed after this preview opened") == true)

            try preview.save()
            // A restore puts the whole file back. The others keep the edit.
            #expect(try text(at: file) == (site == .restore ? "" : edit) + site.saved)
            withExtendedLifetime(screen) {}
        }
    }

    @Test("A change the file has by now is done, and nothing is written", arguments: Site.allCases)
    func madeSince(site: Site) throws {
        try withFile { file in
            let (preview, screen) = try open(site, for: file)
            try write(site.saved, to: file)

            try preview.save()
            #expect(preview.diff == nil)
            #expect(try text(at: file) == site.saved)
            #expect(ConfigBackupStore.standard.storedBackups(for: file).isEmpty)
            withExtendedLifetime(screen) {}
        }
    }

    // MARK: - Rule Detail

    @Test("Rule Detail previews nothing where the save would be refused")
    func refusedInRuleDetail() throws {
        try withFile { file in
            try write("only_rules:\n  - force_cast\n", to: file)
            let model = RuleDetailViewModel(
                rule: Self.rule("force_cast"), yamlEngine: YAMLConfigurationEngine(configPath: file)
            )
            try model.loadConfiguration()
            model.updateEnabled(false)
            let preview = ConfigChangePreview(name: "")
            #expect(throws: (any Error).self) { try preview.show(model.prepareSave) }
            #expect(preview.diff == nil)
            #expect(model.saveError != nil)
            #expect(model.pendingChanges != nil, "the edit is still there")
        }
    }

    @Test("Without a workspace Rule Detail says so")
    func ruleDetailWithoutWorkspace() {
        let model = RuleDetailViewModel(rule: Self.rule("force_cast"))
        model.updateEnabled(false)
        #expect(throws: RuleConfigurationError.noWorkspace) { try model.prepareSave() }
    }

    // MARK: - Rule Audit

    @Test("Enabling a rule from the audit marks it as on once it is saved, and keeps the rest of the selection")
    func auditMarksEnabled() throws {
        try withFile { file in
            let model = RuleAuditModel(
                auditEntries: ["todo", "force_try"].map {
                    RuleAuditEntry(rule: Self.rule($0), impactResult: nil, isCurrentlyEnabled: false)
                },
                selectedRules: ["todo", "force_try"]
            )
            try model.preview.show {
                try RuleAuditView.prepareEnabling(
                    ["todo"], configPath: file, rules: [Self.rule("todo")], onEnabled: model.markEnabled
                )
            }
            #expect(model.auditEntries.map(\.isCurrentlyEnabled) == [false, false], "not until it is saved")
            try model.preview.save()
            #expect(model.auditEntries.map(\.isCurrentlyEnabled) == [true, false])
            #expect(model.selectedRules == ["force_try"])
        }
    }

    @Test("A rule that the file has on by now is shown as on, whenever that turns out", arguments: [true, false])
    func auditCatchesUp(beforePreview: Bool) throws {
        try withFile { file in
            let model = RuleAuditModel(auditEntries: [
                RuleAuditEntry(rule: Self.rule("todo"), impactResult: nil, isCurrentlyEnabled: false),
            ])
            if beforePreview { try write(Site.ruleAudit.saved, to: file) }
            try model.preview.show {
                try RuleAuditView.prepareEnabling(
                    ["todo"], configPath: file, rules: [Self.rule("todo")], onEnabled: model.markEnabled
                )
            }
            #expect(model.preview.isNeeded == !beforePreview)
            #expect((model.preview.note != nil) == beforePreview, "it says why there is nothing to save")
            if !beforePreview {
                try write(Site.ruleAudit.saved, to: file)
                try model.preview.save()
            }
            #expect(model.auditEntries.map(\.isCurrentlyEnabled) == [true])
        }
    }

    // MARK: - Version History

    @Test("Restoring where the file is gone says that it creates one")
    func restoringAMissingFile() throws {
        try withFile { file in
            try FileManager.default.removeItem(at: file)
            let (preview, screen) = try open(.restore, for: file)
            #expect(preview.note?.contains("so this creates it") == true)
            #expect(preview.note?.contains("Version History keeps") == false)
            #expect(preview.note?.contains("only the text is compared") == false)
            try preview.save()
            #expect(try text(at: file) == Site.restore.saved)
            withExtendedLifetime(screen) {}
        }
    }

    @Test("A file with Windows line endings has no empty rows in the diff")
    func windowsLineEndings() {
        #expect(ConfigDiffPreviewView.text("a: 1\r\nb: 2\r\n") == "a: 1\nb: 2\n")
    }

    @Test("A version can be restored over a file that can't be read, and the preview says what it compares")
    func restoringOverABrokenFile() throws {
        try withFile { file in
            try write("disabled_rules: [unclosed\n", to: file)
            let (preview, screen) = try open(.restore, for: file)
            #expect(preview.diff?.before == "disabled_rules: [unclosed\n")
            #expect(preview.note?.contains("only the text is compared") == true)
            try preview.save()
            #expect(try text(at: file) == Site.restore.saved)
            withExtendedLifetime(screen) {}
        }
    }
}
