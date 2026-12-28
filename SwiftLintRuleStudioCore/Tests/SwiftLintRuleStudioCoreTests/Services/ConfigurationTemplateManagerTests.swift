//
//  ConfigurationTemplateManagerTests.swift
//  SwiftLintRuleStudioTests
//
//  Unit tests for ConfigurationTemplateManager
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct ConfigurationTemplateManagerTests {
    // MARK: - Built-in Templates Tests

    @Test("Built-in templates exist")
    func testBuiltInTemplatesExist() {
        let manager = ConfigurationTemplateManager()
        let templates = manager.builtInTemplates

        #expect(templates.count == 9) // 3 project types x 3 styles
    }

    @Test("Each covered project type has all coding styles")
    func testEachProjectTypeHasAllStyles() {
        let manager = ConfigurationTemplateManager()
        let templates = manager.builtInTemplates

        // Only check project types that have built-in templates
        let coveredProjectTypes = Set(templates.map(\.projectType))
        for projectType in coveredProjectTypes {
            let projectTemplates = templates.filter { $0.projectType == projectType }
            let styles = Set(projectTemplates.map(\.codingStyle))
            #expect(
                styles.count == ConfigurationTemplate.CodingStyle.allCases.count,
                "Project type \(projectType) should have all coding styles"
            )
        }
    }

    @Test("All built-in templates have unique IDs")
    func testBuiltInTemplatesHaveUniqueIds() {
        let manager = ConfigurationTemplateManager()
        let templates = manager.builtInTemplates

        let ids = Set(templates.map(\.id))
        #expect(ids.count == templates.count)
    }

    @Test("All built-in templates have valid YAML content")
    func testBuiltInTemplatesHaveValidYAML() {
        let manager = ConfigurationTemplateManager()
        let templates = manager.builtInTemplates

        for template in templates {
            #expect(template.yamlContent.isEmpty == false, "Template \(template.name) has empty YAML")
            #expect(
                template.yamlContent.contains("#") || template.yamlContent.contains(":"),
                "Template \(template.name) should have valid YAML structure"
            )
        }
    }

    @Test("All built-in templates are marked as built-in")
    func testBuiltInTemplatesAreMarkedAsBuiltIn() {
        let manager = ConfigurationTemplateManager()
        let templates = manager.builtInTemplates

        for template in templates {
            #expect(template.isBuiltIn, "Template \(template.name) should be marked as built-in")
        }
    }

    // MARK: - Filter Tests

    @Test("Can filter templates by project type")
    func testFilterByProjectType() {
        let manager = ConfigurationTemplateManager()

        let iosCount = manager.templates(for: .iOSApp).count
        let macOSCount = manager.templates(for: .macOSApp).count
        let packageCount = manager.templates(for: .swiftPackage).count

        #expect(iosCount == 3)
        #expect(macOSCount == 3)
        #expect(packageCount == 3)
    }

    @Test("Can filter templates by coding style")
    func testFilterByCodingStyle() {
        let manager = ConfigurationTemplateManager()

        let strictCount = manager.templates(for: .strict).count
        let balancedCount = manager.templates(for: .balanced).count
        let lenientCount = manager.templates(for: .lenient).count

        #expect(strictCount == 3)
        #expect(balancedCount == 3)
        #expect(lenientCount == 3)
    }

    // MARK: - ConfigurationTemplate Tests

    @Test("ConfigurationTemplate is equatable")
    func testConfigurationTemplateEquatable() {
        let template1 = BuiltInTemplates.iOSStrict
        let template2 = BuiltInTemplates.iOSStrict
        let template3 = BuiltInTemplates.iOSBalanced

        #expect(template1 == template2)
        #expect(template1 != template3)
    }

    @Test("ConfigurationTemplate is codable")
    func testConfigurationTemplateCodable() throws {
        let template = BuiltInTemplates.iOSStrict

        let encoder = JSONEncoder()
        let data = try encoder.encode(template)

        let decoder = JSONDecoder()
        let decoded = try decoder.decode(ConfigurationTemplate.self, from: data)

        #expect(decoded.id == template.id)
        #expect(decoded.name == template.name)
        #expect(decoded.description == template.description)
        #expect(decoded.projectType == template.projectType)
        #expect(decoded.codingStyle == template.codingStyle)
        #expect(decoded.yamlContent == template.yamlContent)
        #expect(decoded.isBuiltIn == template.isBuiltIn)
    }

    // MARK: - ProjectType Tests

    @Test("ProjectType has display values")
    func testProjectTypeDisplayValues() {
        #expect(ConfigurationTemplate.ProjectType.iOSApp.rawValue == "iOS App")
        #expect(ConfigurationTemplate.ProjectType.macOSApp.rawValue == "macOS App")
        #expect(ConfigurationTemplate.ProjectType.swiftPackage.rawValue == "Swift Package")
        #expect(ConfigurationTemplate.ProjectType.tvOSApp.rawValue == "tvOS App")
        #expect(ConfigurationTemplate.ProjectType.watchOSApp.rawValue == "watchOS App")
    }

    @Test("ProjectType has icons")
    func testProjectTypeIcons() {
        #expect(ConfigurationTemplate.ProjectType.iOSApp.icon.isEmpty == false)
        #expect(ConfigurationTemplate.ProjectType.macOSApp.icon.isEmpty == false)
        #expect(ConfigurationTemplate.ProjectType.swiftPackage.icon.isEmpty == false)
        #expect(ConfigurationTemplate.ProjectType.tvOSApp.icon.isEmpty == false)
        #expect(ConfigurationTemplate.ProjectType.watchOSApp.icon.isEmpty == false)
    }

    // MARK: - CodingStyle Tests

    @Test("CodingStyle has display values")
    func testCodingStyleDisplayValues() {
        #expect(ConfigurationTemplate.CodingStyle.strict.rawValue == "Strict")
        #expect(ConfigurationTemplate.CodingStyle.balanced.rawValue == "Balanced")
        #expect(ConfigurationTemplate.CodingStyle.lenient.rawValue == "Lenient")
    }

    @Test("CodingStyle has descriptions")
    func testCodingStyleDescriptions() {
        #expect(ConfigurationTemplate.CodingStyle.strict.description.isEmpty == false)
        #expect(ConfigurationTemplate.CodingStyle.balanced.description.isEmpty == false)
        #expect(ConfigurationTemplate.CodingStyle.lenient.description.isEmpty == false)
    }

    // MARK: - TemplateError Tests

    @Test("TemplateError has error descriptions")
    func testTemplateErrorDescriptions() {
        #expect(TemplateError.cannotDeleteBuiltIn.errorDescription != nil)
        #expect(TemplateError.serializationFailed.errorDescription != nil)
        #expect(TemplateError.templateNotFound.errorDescription != nil)
    }

    // MARK: - Template Application Tests

    @Test("Can apply template to file")
    func testApplyTemplate() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let configPath = tempDir.appendingPathComponent("test_\(UUID()).swiftlint.yml")

        defer {
            try? FileManager.default.removeItem(at: configPath)
        }

        let manager = ConfigurationTemplateManager()
        let template = BuiltInTemplates.iOSBalanced
        try manager.applyTemplate(template, to: configPath)

        let content = try String(contentsOf: configPath, encoding: .utf8)
        #expect(content == BuiltInTemplates.iOSBalanced.yamlContent + "\n")
    }

    /// A project folder with this `.swiftlint.yml`, or none, and a manager that keeps its backups beside it.
    private func withProject(
        _ yaml: String?,
        _ body: (ConfigurationTemplateManager, URL, ConfigBackupStore) throws -> Void
    ) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Templates-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let configPath = folder.appendingPathComponent(".swiftlint.yml")
        try yaml?.write(to: configPath, atomically: true, encoding: .utf8)
        let backups = ConfigBackupStore(root: folder.appendingPathComponent("Backups"))
        let manager = ConfigurationTemplateManager(
            templatesDirectory: folder.appendingPathComponent("Templates"), backups: backups
        )
        try body(manager, configPath, backups)
    }

    @Test("Every built-in template is saved as it is written, and as its preview has it", arguments: 0..<9)
    func appliesEveryTemplateAsPreviewed(index: Int) throws {
        #expect(BuiltInTemplates.all.count == 9)
        let template = BuiltInTemplates.all[index]
        try withProject("disabled_rules: [todo]\ncustom_rules: {ours: {regex: ours}}\n") { manager, configPath, _ in
            let diff = try manager.diff(applying: template, to: configPath)
            #expect(diff.changes?.isEmpty == false)
            try manager.applyTemplate(template, to: configPath)

            #expect(try String(contentsOf: configPath, encoding: .utf8) == template.yamlContent + "\n")
            let saved = try YAMLConfigurationEngine.loadConfig(at: configPath)
            let serialized = try YAMLConfigurationEngine.serialize(saved)
            #expect(serialized == diff.after)
            let again = try manager.diff(applying: template, to: configPath)
            #expect(again.before == again.after && !again.hasChanges)
        }
    }

    @Test("The file a template replaces is backed up, byte for byte")
    func backsUpTheReplacedFile() throws {
        let yaml = "# Ours\ndisabled_rules: [todo] # for now\n"
        try withProject(yaml) { manager, configPath, backups in
            try manager.applyTemplate(BuiltInTemplates.iOSLenient, to: configPath)
            let kept = try #require(backups.storedBackups(for: configPath).first)
            #expect(try String(contentsOf: kept.path, encoding: .utf8) == yaml)
        }
    }

    @Test("A preview writes nothing, and a project with no file gets one without a backup")
    func appliesToProjectWithoutFile() throws {
        try withProject(nil) { manager, configPath, backups in
            _ = try manager.diff(applying: BuiltInTemplates.iOSLenient, to: configPath)
            #expect(!FileManager.default.fileExists(atPath: configPath.path))
            try manager.applyTemplate(BuiltInTemplates.iOSLenient, to: configPath)
            #expect(FileManager.default.fileExists(atPath: configPath.path))
            #expect(backups.storedBackups(for: configPath).isEmpty)
        }
    }

    @Test("A template that isn't a configuration leaves the file alone")
    func refusesBrokenTemplate() throws {
        let broken = ConfigurationTemplate(
            id: UUID(), name: "Broken", description: "", projectType: .iOSApp, codingStyle: .strict,
            yamlContent: "only_rules: [unclosed\n"
        )
        try withProject("disabled_rules: [todo]\n") { manager, configPath, _ in
            #expect(throws: (any Error).self) { try manager.diff(applying: broken, to: configPath) }
            #expect(throws: (any Error).self) { try manager.applyTemplate(broken, to: configPath) }
            let text = try String(contentsOf: configPath, encoding: .utf8)
            #expect(text == "disabled_rules: [todo]\n")
        }
    }

    // MARK: - BuiltInTemplates Specific Tests

    @Test("iOS Strict template has expected opt-in rules")
    func testIOSStrictTemplate() {
        let template = BuiltInTemplates.iOSStrict

        #expect(template.projectType == .iOSApp)
        #expect(template.codingStyle == .strict)
        #expect(template.yamlContent.contains("opt_in_rules"))
        #expect(template.yamlContent.contains("force_unwrapping"))
    }

    @Test("iOS Lenient template disables many rules")
    func testIOSLenientTemplate() {
        let template = BuiltInTemplates.iOSLenient

        #expect(template.projectType == .iOSApp)
        #expect(template.codingStyle == .lenient)
        #expect(template.yamlContent.contains("disabled_rules"))
        #expect(template.yamlContent.contains("line_length"))
    }

    @Test("Swift Package templates exclude .build directory")
    func testPackageTemplatesExcludeBuild() {
        let packageTemplates = [
            BuiltInTemplates.packageStrict,
            BuiltInTemplates.packageBalanced,
            BuiltInTemplates.packageLenient,
        ]

        for template in packageTemplates {
            #expect(
                template.yamlContent.contains(".build"),
                "Package template \(template.name) should exclude .build"
            )
        }
    }

    @Test("All templates exclude common dependency directories")
    func testTemplatesExcludeCommonDirs() {
        let templates = BuiltInTemplates.all

        for template in templates {
            // At minimum, most should exclude something
            #expect(
                template.yamlContent.contains("excluded"),
                "Template \(template.name) should have excluded paths"
            )
        }
    }
}
