//
//  ConfigurationTemplateManager.swift
//  SwiftLintRuleStudio
//
//  Service for managing SwiftLint configuration templates
//

import Combine
import Foundation

/// Represents a configuration template
public struct ConfigurationTemplate: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let name: String
    public let description: String
    public let projectType: ProjectType
    public let codingStyle: CodingStyle
    public let yamlContent: String
    public let isBuiltIn: Bool

    public enum ProjectType: String, Codable, CaseIterable, Sendable {
        case iOSApp = "iOS App"
        case macOSApp = "macOS App"
        case swiftPackage = "Swift Package"
        case tvOSApp = "tvOS App"
        case watchOSApp = "watchOS App"

        public var icon: String {
            switch self {
            case .iOSApp: return "iphone"
            case .macOSApp: return "desktopcomputer"
            case .swiftPackage: return "shippingbox"
            case .tvOSApp: return "appletv"
            case .watchOSApp: return "applewatch"
            }
        }
    }

    public enum CodingStyle: String, Codable, CaseIterable, Sendable {
        case strict = "Strict"
        case balanced = "Balanced"
        case lenient = "Lenient"

        public var description: String {
            switch self {
            case .strict:
                return "Maximum code quality enforcement with all recommended rules"

            case .balanced:
                return "Good balance between code quality and developer flexibility"

            case .lenient:
                return "Minimal rules focused on critical issues only"
            }
        }
    }

    public init(
        id: UUID,
        name: String,
        description: String,
        projectType: ProjectType,
        codingStyle: CodingStyle,
        yamlContent: String,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.projectType = projectType
        self.codingStyle = codingStyle
        self.yamlContent = yamlContent
        self.isBuiltIn = isBuiltIn
    }

    /// Everything about a new user template except the YAML it is made from.
    ///
    /// `identifier` is defaulted rather than read at the point of use: it is also the template's
    /// filename on disk, so a caller that can name it can assert what was written and where.
    public struct Draft: Sendable, Equatable, Hashable {
        public let identifier: UUID
        public let name: String
        public let description: String
        public let projectType: ProjectType
        public let codingStyle: CodingStyle

        public init(
            name: String,
            description: String,
            projectType: ProjectType,
            codingStyle: CodingStyle,
            identifier: UUID = UUID()
        ) {
            self.identifier = identifier
            self.name = name
            self.description = description
            self.projectType = projectType
            self.codingStyle = codingStyle
        }
    }
}

/// Protocol for configuration template management
public protocol ConfigurationTemplateManagerProtocol {
    /// All built-in templates
    var builtInTemplates: [ConfigurationTemplate] { get }

    /// User-created templates
    var userTemplates: [ConfigurationTemplate] { get }

    /// All templates (built-in + user)
    var allTemplates: [ConfigurationTemplate] { get }

    /// What applying a template would change in the configuration at a path
    func diff(
        applying template: ConfigurationTemplate,
        to configPath: URL
    ) throws -> YAMLConfigurationEngine.ConfigDiff

    /// Replace the configuration at a path with a template, backing it up first
    func applyTemplate(_ template: ConfigurationTemplate, to configPath: URL) throws

    /// Save a configuration as a user template
    func saveAsTemplate(
        _ draft: ConfigurationTemplate.Draft,
        from config: YAMLConfigurationEngine.YAMLConfig
    ) throws -> ConfigurationTemplate

    /// Delete a user template
    func deleteTemplate(_ template: ConfigurationTemplate) throws

    /// Get templates filtered by project type
    func templates(for projectType: ConfigurationTemplate.ProjectType) -> [ConfigurationTemplate]

    /// Get templates filtered by coding style
    func templates(for codingStyle: ConfigurationTemplate.CodingStyle) -> [ConfigurationTemplate]
}

/// Errors for template operations
public enum TemplateError: LocalizedError, Sendable {
    case cannotDeleteBuiltIn
    case serializationFailed
    case templateNotFound

    public var errorDescription: String? {
        switch self {
        case .cannotDeleteBuiltIn:
            return "Cannot delete built-in templates"

        case .serializationFailed:
            return "Failed to serialize configuration"

        case .templateNotFound:
            return "Template not found"
        }
    }
}

/// Service for managing configuration templates
public class ConfigurationTemplateManager: ConfigurationTemplateManagerProtocol {
    private let fileManager = FileManager.default
    private let userTemplatesDirectory: URL
    private let backups: ConfigBackupStore
    private let now: DateProvider

    @Published public private(set) var userTemplates: [ConfigurationTemplate] = []

    /// - Parameter templatesDirectory: Where user templates are stored. Defaults to the app's
    ///   own directory under Application Support, which is what the app wants and what a test
    ///   must not touch — every test in this suite constructs a manager, and until this parameter
    ///   existed each of them created and read the real user's template directory. That is why
    ///   `saveAsTemplate`, `deleteTemplate` and `loadUserTemplates` had no tests at all: there was
    ///   no way to exercise them without writing into the user's data.
    /// - Parameter backups: Where the file a template replaces is kept.
    /// - Parameter now: The time a backup is given.
    public init(
        templatesDirectory: URL? = nil,
        backups: ConfigBackupStore = .standard,
        now: DateProvider = .system
    ) {
        self.backups = backups
        self.now = now
        if let templatesDirectory {
            userTemplatesDirectory = templatesDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            userTemplatesDirectory = appSupport
                .appendingPathComponent("SwiftLintRuleStudio")
                .appendingPathComponent("Templates")
        }

        // Create directory if needed
        try? fileManager.createDirectory(at: userTemplatesDirectory, withIntermediateDirectories: true)

        // Load user templates
        loadUserTemplates()
    }

    public var builtInTemplates: [ConfigurationTemplate] {
        BuiltInTemplates.all
    }

    public var allTemplates: [ConfigurationTemplate] {
        builtInTemplates + userTemplates
    }

    public func diff(
        applying template: ConfigurationTemplate,
        to configPath: URL
    ) throws -> YAMLConfigurationEngine.ConfigDiff {
        let current = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: configPath)
        let replacement = try YAMLConfigurationEngine.parse(template.yamlContent)
        return YAMLConfigurationEngine.diff(
            from: current,
            to: ConfigTreeDiscovery.knowingLinkedRules(replacement, at: configPath),
            savedTo: configPath,
            keepingLayoutOf: Self.layout(of: template)
        )
    }

    /// The template's comments and layout stay, as those of an imported file do. A project with no file yet gets one.
    public func applyTemplate(_ template: ConfigurationTemplate, to configPath: URL) throws {
        try YAMLConfigurationEngine.save(
            YAMLConfigurationEngine.parse(template.yamlContent),
            to: configPath,
            keepingLayoutOf: Self.layout(of: template),
            backups: backups,
            now: now
        )
    }

    private static func layout(of template: ConfigurationTemplate) -> YAMLConfigurationEngine.LayoutSource {
        let text = template.yamlContent
        return .text(text.hasSuffix("\n") ? text : text + "\n")
    }

    public func saveAsTemplate(
        _ draft: ConfigurationTemplate.Draft,
        from config: YAMLConfigurationEngine.YAMLConfig
    ) throws -> ConfigurationTemplate {
        // Serialization needs no file. This used to build an engine at `/tmp/temp.yml` — a
        // path that was never read, never written, and never existed — because `serialize`
        // was spelled as an instance method on a type whose only stored state is a config
        // path it does not use.
        let yamlContent = try YAMLConfigurationEngine.serialize(config)

        let template = ConfigurationTemplate(
            id: draft.identifier,
            name: draft.name,
            description: draft.description,
            projectType: draft.projectType,
            codingStyle: draft.codingStyle,
            yamlContent: yamlContent,
            isBuiltIn: false
        )

        // Save to disk
        let templatePath = userTemplatesDirectory.appendingPathComponent("\(template.id.uuidString).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(template)
        try data.write(to: templatePath)

        userTemplates.append(template)
        return template
    }

    public func deleteTemplate(_ template: ConfigurationTemplate) throws {
        guard !template.isBuiltIn else {
            throw TemplateError.cannotDeleteBuiltIn
        }

        let templatePath = userTemplatesDirectory.appendingPathComponent("\(template.id.uuidString).json")
        try fileManager.removeItem(at: templatePath)
        userTemplates.removeAll { $0.id == template.id }
    }

    public func templates(for projectType: ConfigurationTemplate.ProjectType) -> [ConfigurationTemplate] {
        allTemplates.filter { $0.projectType == projectType }
    }

    public func templates(for codingStyle: ConfigurationTemplate.CodingStyle) -> [ConfigurationTemplate] {
        allTemplates.filter { $0.codingStyle == codingStyle }
    }

    // MARK: - Private Methods

    private func loadUserTemplates() {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: userTemplatesDirectory,
            includingPropertiesForKeys: nil
        ) else { return }

        let decoder = JSONDecoder()
        userTemplates = contents.compactMap { url -> ConfigurationTemplate? in
            guard url.pathExtension == "json",
                  let data = try? Data(contentsOf: url),
                  let template = try? decoder.decode(ConfigurationTemplate.self, from: data) else {
                return nil
            }
            return template
        }
    }
}
