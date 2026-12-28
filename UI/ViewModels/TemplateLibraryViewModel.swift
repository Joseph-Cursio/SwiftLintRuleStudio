//
//  TemplateLibraryViewModel.swift
//  SwiftLintRuleStudio
//
//  View model for finding a configuration template, previewing it and applying it
//

import Foundation
import Observation
import SwiftLintRuleStudioCore

@MainActor
@Observable
final class TemplateLibraryViewModel {
    var projectType: ConfigurationTemplate.ProjectType?
    var codingStyle: ConfigurationTemplate.CodingStyle?
    var searchText = ""
    var selection: ConfigurationTemplate.ID? {
        didSet { if selection != oldValue { appliedNote = nil } }
    }

    /// What the template under review would change: set by `preview(_:)`, cleared by `apply()` and `cancel()`.
    var diff: YAMLConfigurationEngine.ConfigDiff?
    /// What the preview says beside `diff`.
    private(set) var note: String?
    /// Shown once a template is applied, until another one is picked.
    private(set) var appliedNote: String?
    /// Why the last preview or save failed.
    var errorMessage: String?

    private var reviewed: ConfigurationTemplate?
    private let templateManager: ConfigurationTemplateManagerProtocol
    private let configPath: URL?

    init(templateManager: ConfigurationTemplateManagerProtocol, configPath: URL?) {
        self.templateManager = templateManager
        self.configPath = configPath
    }

    // MARK: - Finding a template

    /// The project types to choose from: those with a template.
    var projectTypes: [ConfigurationTemplate.ProjectType] {
        ConfigurationTemplate.ProjectType.allCases.filter { !templateManager.templates(for: $0).isEmpty }
    }

    var builtInTemplates: [ConfigurationTemplate] {
        templateManager.builtInTemplates.filter(isShown)
    }

    var userTemplates: [ConfigurationTemplate] {
        templateManager.userTemplates.filter(isShown)
    }

    /// The template picked in the list, unless the filters hide it.
    var selectedTemplate: ConfigurationTemplate? {
        (builtInTemplates + userTemplates).first { $0.id == selection }
    }

    private func isShown(_ template: ConfigurationTemplate) -> Bool {
        if let projectType, template.projectType != projectType { return false }
        if let codingStyle, template.codingStyle != codingStyle { return false }
        let search = searchText.trimmingCharacters(in: .whitespaces)
        return search.isEmpty
            || template.name.localizedCaseInsensitiveContains(search)
            || template.description.localizedCaseInsensitiveContains(search)
    }

    // MARK: - Applying it

    var canApply: Bool { configPath != nil }

    /// Whether saving what is under review changes the file.
    var previewRewritesConfig: Bool {
        guard let diff else { return false }
        return diff.hasChanges || diff.before != diff.after
    }

    private var hasFile: Bool {
        configPath.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// Puts what `template` would change under review. Nothing is written.
    func preview(_ template: ConfigurationTemplate) {
        guard let configPath else { return }
        appliedNote = nil
        do {
            diff = try templateManager.diff(applying: template, to: configPath)
            reviewed = template
            errorMessage = nil
            note = hasFile && previewRewritesConfig
                ? "The template replaces everything in the file. Version History keeps the file as it is now."
                : nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Writes the reviewed template, backing the file up first, and announces the change.
    func apply() {
        do {
            try writeTemplate()
        } catch is OutdatedPreviewError {
            // The preview is still up, and says so.
        } catch {
            // Close the preview first: the alert can't appear over the sheet.
            cancel()
            errorMessage = error.localizedDescription
        }
    }

    /// Writes the reviewed template. One that can't be written stays under review.
    ///
    /// If the file was edited in another app since, the change to the file as it is now is put under review
    /// instead, and ``OutdatedPreviewError`` thrown.
    func writeTemplate() throws {
        guard let configPath, let template = reviewed, let shown = diff else { return }
        let now = try templateManager.diff(applying: template, to: configPath)
        guard now.hasChanges || now.before != now.after else {
            // The file has become the template by now, so there is nothing left to write.
            finish("Your .swiftlint.yml is this template already.")
            return
        }
        guard now.showsTheSame(as: shown) else {
            let outdated = OutdatedPreviewError()
            note = outdated.localizedDescription
            diff = now
            throw outdated
        }
        let replacesFile = hasFile
        try templateManager.applyTemplate(template, to: configPath)
        finish(replacesFile
            ? "Your .swiftlint.yml is now this template. Version History has the file as it was before."
            : "Your project now has a .swiftlint.yml, made from this template.")
    }

    /// Closes the preview, says how it went and announces the change.
    private func finish(_ outcome: String) {
        cancel()
        appliedNote = outcome
        NotificationCenter.default.post(
            name: .ruleConfigurationDidChange,
            object: nil,
            userInfo: ["template": true]
        )
    }

    func cancel() {
        diff = nil
        note = nil
        reviewed = nil
    }
}
