//
//  ConfigurationPreviewsUnsavedTests.swift
//  SwiftLintRuleStudioTests
//
//  The import, migration, repair and template previews: when there is something to save, and what saving it or
//  letting it go does
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

/// Serves one configuration for any URL.
private struct FixedConfigFetcher: URLConfigFetcherProtocol {
    let yaml: String

    func fetchConfig(from _: URL) throws -> String { yaml }
    func validateURL(_: URL) -> URLValidationResult { .valid }
}

@MainActor
struct ConfigurationPreviewsUnsavedTests {
    enum Preview: CaseIterable {
        case `import`, migration, repair, template

        /// A configuration the preview changes, and what it adds to it.
        var original: String {
            switch self {
            case .import: "excluded: [Pods]\n"
            case .migration: "opt_in_rules:\n  - redundant_self_in_closure\n"
            case .repair: "only_rules: [force_cast]\nopt_in_rules: [empty_count]\n"
            case .template: "excluded: [Pods]\n"
            }
        }

        var savedText: String {
            switch self {
            case .import: "line_length"
            case .migration: "- redundant_self\n"
            case .repair: "- empty_count"
            case .template: "- line_length"
            }
        }
    }

    /// The view model with its preview on screen.
    private func holder(of preview: Preview, configPath: URL) async throws -> any UnsavedChangeHolder {
        switch preview {
        case .import:
            let service = ConfigImportService(fetcher: FixedConfigFetcher(yaml: "disabled_rules: [line_length]\n"))
            return await fetched(service, configPath: configPath)

        case .migration:
            let model = MigrationAssistantViewModel(
                assistant: MigrationAssistant(),
                swiftLintCLI: FixedVersionCLI(version: "0.63.0"),
                configPath: configPath
            )
            model.previousVersion = "0.62.0"
            model.detectMigrations()
            await model.detectTask?.value
            #expect(model.unsavedChange == nil, "a plan isn't a preview yet")
            model.previewChanges()
            return model

        case .repair:
            let model = RuleListsFixViewModel(configPath: configPath)
            #expect(model.unsavedChange == nil)
            model.prepareFix()
            return model

        case .template:
            let model = TemplateLibraryViewModel(
                templateManager: ConfigurationTemplateManager(), configPath: configPath
            )
            #expect(model.unsavedChange == nil)
            model.preview(BuiltInTemplates.packageLenient)
            return model
        }
    }

    private func fetched(_ service: ConfigImportService, configPath: URL) async -> ConfigImportViewModel {
        let model = ConfigImportViewModel(importService: service, configPath: configPath)
        #expect(model.unsavedChange == nil)
        model.urlString = "https://example.com/.swiftlint.yml"
        model.fetchPreview()
        await model.fetchTask?.value
        return model
    }

    private func text(at configPath: URL) throws -> String {
        try String(contentsOf: configPath, encoding: .utf8)
    }

    @Test("a preview is unsaved until it is saved", arguments: Preview.allCases)
    func saving(preview: Preview) async throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: preview.original)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let holder = try await holder(of: preview, configPath: configPath)
        #expect(holder.unsavedChange != nil)

        try holder.saveUnsavedChange()
        #expect(holder.unsavedChange == nil)
        #expect(try text(at: configPath).contains(preview.savedText))
    }

    @Test("a preview let go leaves the file alone", arguments: Preview.allCases)
    func discarding(preview: Preview) async throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: preview.original)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let holder = try await holder(of: preview, configPath: configPath)

        holder.discardUnsavedChange()
        #expect(holder.unsavedChange == nil)
        #expect(try text(at: configPath) == preview.original)
    }

    @Test("a preview that can't be saved says why and stays unsaved", arguments: Preview.allCases)
    func failingToSave(preview: Preview) async throws {
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: preview.original)
        let folder = configPath.deletingLastPathComponent().path
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
            RuleDetailViewModelTestHelpers.cleanupTempFile(configPath)
        }
        let holder = try await holder(of: preview, configPath: configPath)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)

        #expect(throws: (any Error).self) { try holder.saveUnsavedChange() }
        #expect(holder.unsavedChange != nil)
        #expect(try text(at: configPath) == preview.original)
    }

    @Test("an import that changes nothing isn't unsaved")
    func importWithoutChanges() async throws {
        let yaml = "disabled_rules:\n  - todo\n"
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: yaml)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let model = await fetched(ConfigImportService(fetcher: FixedConfigFetcher(yaml: yaml)), configPath: configPath)
        #expect(model.preview != nil)
        #expect(model.unsavedChange == nil)
    }
}
