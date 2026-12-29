//
//  SharedConfigNoticeTests.swift
//  SwiftLintRuleStudioTests
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

@MainActor
struct SharedConfigNoticeTests {
    /// A project's config: a link to `shared.yml` beside it, or a plain file.
    private func makeConfig(isLink: Bool) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let shared = folder.appendingPathComponent("shared.yml")
        try "strict: true\n".write(to: shared, atomically: true, encoding: .utf8)
        let config = folder.appendingPathComponent(".swiftlint.yml")
        if isLink {
            try FileManager.default.createSymbolicLink(atPath: config.path, withDestinationPath: "shared.yml")
        } else {
            try FileManager.default.copyItem(at: shared, to: config)
        }
        return config
    }

    private func preview(configPath: URL, showsSave: Bool = true) -> ConfigDiffPreviewView {
        ConfigDiffPreviewView(
            diff: YAMLConfigurationEngine.ConfigDiff(
                addedRules: ["todo"], removedRules: [], modifiedRules: [], before: "", after: "opt_in_rules: [todo]"
            ),
            ruleName: ".swiftlint.yml",
            configPath: configPath,
            onSave: {
                // Nothing is saved here.
            },
            onCancel: {
                // Nothing to cancel.
            },
            showsSave: showsSave
        )
    }

    @Test("names the file that a save changes")
    func namesFile() throws {
        let config = try makeConfig(isLink: true)
        defer { try? FileManager.default.removeItem(at: config.deletingLastPathComponent()) }
        let text = try #require(SharedConfigNotice.text(for: config))
        #expect(text.hasPrefix(".swiftlint.yml is a link to "))
        #expect(text.contains("/shared.yml. Your change goes to that file"))
        // The view that shows the notice may be gone by the time the app asks about unsaved changes.
        #expect(UnsavedChangesAlert.question(about: ["Todo"], in: "App", configPath: config).hasSuffix(text))
    }

    @Test("says that a missing file will be made")
    func missingFile() throws {
        let config = try makeConfig(isLink: true)
        let folder = config.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.removeItem(at: folder.appendingPathComponent("shared.yml"))
        #expect(SharedConfigNotice.text(for: config)?.hasSuffix("isn't there. Your change creates that file.") == true)
    }

    @Test("Version History gives the size of the file, not of the link")
    func sizeInVersionHistory() throws {
        let config = try makeConfig(isLink: true)
        let folder = config.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let backups = ConfigBackupStore(root: folder.appendingPathComponent("backups"))
        let viewModel = ConfigVersionHistoryViewModel(
            service: ConfigVersionHistoryService(backups: backups), configPath: config
        )
        viewModel.loadBackups()
        #expect(viewModel.current?.fileSize == Int64("strict: true\n".utf8.count))
    }

    @Test("says nothing for a plain file, or with no configuration")
    func saysNothing() throws {
        let config = try makeConfig(isLink: false)
        defer { try? FileManager.default.removeItem(at: config.deletingLastPathComponent()) }
        #expect(SharedConfigNotice.text(for: config) == nil)
        #expect(SharedConfigNotice.text(for: nil) == nil)
    }

    @Test("a preview has the notice when it can save through a link", arguments: [
        (isLink: true, showsSave: true, expected: true),
        (isLink: true, showsSave: false, expected: false),
        (isLink: false, showsSave: true, expected: false),
    ])
    func previewHasNotice(isLink: Bool, showsSave: Bool, expected: Bool) throws {
        let config = try makeConfig(isLink: isLink)
        defer { try? FileManager.default.removeItem(at: config.deletingLastPathComponent()) }
        let view = try preview(configPath: config, showsSave: showsSave).inspect()
        #expect(((try? view.find(SharedConfigNotice.self)) != nil) == expected)
    }
}
