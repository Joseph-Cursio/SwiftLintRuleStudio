//
//  TemplateLibraryViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Finding a template, previewing it and applying it (#374)
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct TemplateLibraryViewModelTests {
    private static let original = "disabled_rules:\n  - force_cast\n"
    private let template = BuiltInTemplates.iOSLenient

    /// A view model for a project with this `.swiftlint.yml`, or none, and the path of that file.
    private func makeModel(yaml: String? = original) throws -> (model: TemplateLibraryViewModel, configPath: URL) {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: yaml ?? "{}\n")
        if yaml == nil { try FileManager.default.removeItem(at: configPath) }
        let templates = configPath.deletingLastPathComponent().appendingPathComponent("Templates")
        let manager = ConfigurationTemplateManager(templatesDirectory: templates)
        return (TemplateLibraryViewModel(templateManager: manager, configPath: configPath), configPath)
    }

    private func text(at configPath: URL) throws -> String {
        try String(contentsOf: configPath, encoding: .utf8)
    }

    // MARK: - Finding

    @Test("only project types with a template are offered")
    func offersTypesWithTemplates() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        #expect(model.projectTypes == [.iOSApp, .macOSApp, .swiftPackage])
    }

    @Test("the filters and the search narrow the list together")
    func filters() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        #expect(model.builtInTemplates.count == 9)
        model.codingStyle = .strict
        #expect(model.builtInTemplates.count == 3)
        model.projectType = .swiftPackage
        #expect(model.builtInTemplates == [BuiltInTemplates.packageStrict])
        model.searchText = " PACKAGE "
        #expect(model.builtInTemplates == [BuiltInTemplates.packageStrict])
        model.searchText = "ios"
        #expect(model.builtInTemplates.isEmpty)
    }

    @Test("a template that the filters hide isn't the selected one")
    func hiddenSelection() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.selection = template.id
        #expect(model.selectedTemplate == template)
        model.codingStyle = .strict
        #expect(model.selectedTemplate == nil)
    }

    // MARK: - Applying

    @Test("a preview writes nothing, and saving it replaces the file")
    func previewsThenApplies() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.selection = template.id
        model.preview(template)
        #expect(model.diff?.before.contains("force_cast") == true)
        #expect(model.note?.contains("replaces everything") == true)
        #expect(try text(at: configPath) == Self.original)

        model.apply()
        #expect(model.diff == nil)
        #expect(model.errorMessage == nil)
        #expect(model.appliedNote?.contains("Version History") == true)
        #expect(try text(at: configPath) == template.yamlContent + "\n")
        #expect(ConfigBackupStore.standard.storedBackups(for: configPath).count == 1)

        model.selection = BuiltInTemplates.iOSStrict.id
        #expect(model.appliedNote == nil)
    }

    @Test("a file edited since the preview is previewed again before it is replaced")
    func editedSince() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.preview(template)
        let edited = "excluded:\n  - Pods\n" + Self.original
        try edited.write(to: configPath, atomically: true, encoding: .utf8)

        model.apply()
        #expect(try text(at: configPath) == edited)
        #expect(model.diff?.before.contains("Pods") == true)
        #expect(model.note == OutdatedPreviewError().localizedDescription)
        #expect(model.appliedNote == nil && model.errorMessage == nil)

        model.apply()
        #expect(try text(at: configPath) == template.yamlContent + "\n")
        #expect(model.diff == nil && model.appliedNote != nil)
    }

    @Test("a file that has become the template since is done, and nothing is written")
    func appliedSince() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.preview(template)
        try template.yamlContent.write(to: configPath, atomically: true, encoding: .utf8)

        try model.saveUnsavedChange()
        #expect(model.unsavedChange == nil && model.diff == nil)
        #expect(model.appliedNote?.contains("already") == true)
        #expect(try text(at: configPath) == template.yamlContent)
        #expect(ConfigBackupStore.standard.storedBackups(for: configPath).isEmpty)
    }

    @Test("a cancelled preview leaves the file alone")
    func cancels() throws {
        let (model, configPath) = try makeModel()
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.preview(template)
        model.cancel()
        model.apply()
        #expect(model.diff == nil && model.appliedNote == nil)
        #expect(try text(at: configPath) == Self.original)
    }

    @Test("a project with no file gets one, and nothing says there was one before")
    func projectWithoutFile() throws {
        let (model, configPath) = try makeModel(yaml: nil)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.preview(template)
        #expect(model.note == nil)
        #expect(model.previewRewritesConfig)
        model.apply()
        #expect(model.appliedNote?.contains("Version History") == false)
        #expect(try text(at: configPath) == template.yamlContent + "\n")
    }

    @Test("a file that is the template already has nothing to save")
    func alreadyApplied() throws {
        let (model, configPath) = try makeModel(yaml: template.yamlContent)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.preview(template)
        #expect(model.diff != nil)
        #expect(!model.previewRewritesConfig)
        #expect(model.unsavedChange == nil)
    }

    @Test("a file that can't be read isn't previewed, and the message says why")
    func unreadableFile() throws {
        let (model, configPath) = try makeModel(yaml: "only_rules: [unclosed\n")
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        model.preview(template)
        #expect(model.diff == nil)
        #expect(model.errorMessage?.contains("line 2") == true, "\(model.errorMessage ?? "no message")")
    }

    @Test("a file that can't be written closes the preview and says why")
    func unwritableFile() throws {
        let (model, configPath) = try makeModel()
        let folder = configPath.deletingLastPathComponent().path
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
            RuleDetailViewModelTestHelpers.cleanupTempFile(configPath)
        }
        model.preview(template)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        model.apply()
        #expect(model.diff == nil && model.appliedNote == nil)
        #expect(model.errorMessage != nil)
        #expect(try text(at: configPath) == Self.original)
    }

    @Test("without a project there is nothing to apply it to")
    func noProject() {
        let model = TemplateLibraryViewModel(templateManager: ConfigurationTemplateManager(), configPath: nil)
        #expect(!model.canApply)
        model.preview(template)
        #expect(model.diff == nil && model.errorMessage == nil)
    }
}
