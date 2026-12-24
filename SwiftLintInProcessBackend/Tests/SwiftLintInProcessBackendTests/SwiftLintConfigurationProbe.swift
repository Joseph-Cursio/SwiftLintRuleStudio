//
//  SwiftLintConfigurationProbe.swift
//  SwiftLintInProcessBackendTests
//
//  What the linked SwiftLint itself makes of a `.swiftlint.yml`, in plain Swift types.
//
//  Kept apart from the tests that compare it with Core: SwiftLintFramework and Core both
//  declare `Rule`, `RuleRegistry` and `Severity`, so no one file can import both and use
//  either unqualified.
//

import Foundation
import SwiftLintFramework
@testable import SwiftLintInProcessBackend

/// SwiftLint's own reading of a configuration, through ``InProcessConfiguration`` — the
/// path the sandboxed edition lints with, which hands the file to SwiftLint's loader,
/// `Configuration(configurationFiles:)` — so nothing here re-implements SwiftLint's rules.
enum SwiftLintConfigurationProbe {
    /// A rule SwiftLint has registered, classified by the protocols it conforms to.
    struct RegisteredRule: Sendable {
        let id: String
        /// Conforms to `OptInRule`. So does every analyzer rule: `AnalyzerRule` refines it.
        let isOptIn: Bool
        /// Conforms to `AnalyzerRule`.
        let isAnalyzer: Bool
    }

    /// A configuration SwiftLint accepted.
    struct Accepted: Sendable {
        /// The identifiers of every rule in `Configuration.rules`. That includes analyzer
        /// rules: `Linter.init` drops them for `swiftlint lint` and keeps only them for
        /// `swiftlint analyze`, so this is the set both commands draw from.
        let enabledRuleIds: Set<String>
        /// `included` as SwiftLint resolved it, relative to the config's folder.
        let included: [String]
        /// `excluded` as SwiftLint resolved it, relative to the config's folder.
        let excluded: [String]
        let strict: Bool
        /// Each enabled rule's settings as SwiftLint parsed them, in its one-line form
        /// (`severity: warning; mandatory_comma: true`).
        let settings: [String: String]
    }

    enum Outcome: Sendable {
        case accepted(Accepted)
        /// SwiftLint refused the file. `reason` carries its message.
        case rejected(reason: String)

        var accepted: Accepted? {
            if case let .accepted(accepted) = self { accepted } else { nil }
        }

        var rejectionReason: String? {
            if case let .rejected(reason) = self { reason } else { nil }
        }
    }

    /// The run-level settings of a root configuration SwiftLint built.
    struct RootSettings: Sendable {
        /// `included`, each entry absolute and standardized.
        let included: [String]
        /// `excluded`, each entry absolute and standardized.
        let excluded: [String]
        let reporter: String?
        let warningThreshold: Int?
        let strict: Bool
        /// As in ``Accepted/settings``.
        let settings: [String: String]
        /// Each custom rule as SwiftLint describes it to its cache, sorted.
        let customRules: [String]
    }

    /// Every rule the in-process SwiftLint has registered.
    static var registeredRules: [RegisteredRule] {
        SwiftLintInProcessActor.prepare()
        return RuleRegistry.shared.list.list
            .map { id, ruleType in
                RegisteredRule(
                    id: id,
                    isOptIn: ruleType is any OptInRule.Type,
                    isAnalyzer: ruleType is any AnalyzerRule.Type
                )
            }
            .sorted { $0.id < $1.id }
    }

    /// The rules that can read `settings`, such as `NSNull()` for `line_length:` with no value.
    static func rulesReading(_ settings: Any) -> Set<String> {
        SwiftLintInProcessActor.prepare()
        return Set(RuleRegistry.shared.list.list.filter { (try? $0.value.init(configuration: settings)) != nil }.keys)
    }

    /// Whether the rule with this identifier can read `settings`.
    static func canRead(_ settings: Any, for ruleId: String) -> Bool {
        SwiftLintInProcessActor.prepare()
        return RuleRegistry.shared.list.list[ruleId].flatMap { try? $0.init(configuration: settings) } != nil
    }

    /// The options of each rule, by its identifier. SwiftLint's own list of them leaves out those that have no value,
    /// so this also looks at the properties of the rule's configuration, and of one that is part of it.
    static var ruleOptions: [String: Set<String>] {
        func keys(in configuration: Any, depth: Int = 0) -> [String] {
            Mirror(reflecting: configuration).children.flatMap { property -> [String] in
                let element = Mirror(reflecting: property.value).children
                guard let key = element.first(where: { $0.label == "key" })?.value as? String else { return [] }
                guard key.isEmpty, depth == 0 else { return [key] }
                return element.first { $0.label == "wrappedValue" }.map { keys(in: $0.value, depth: 1) } ?? []
            }
        }
        func options(of ruleType: (some SwiftLintFramework.Rule).Type) -> Set<String> {
            let configuration = ruleType.init().configuration
            return configuration.supportedKeys.union(keys(in: configuration))
        }
        SwiftLintInProcessActor.prepare()
        return RuleRegistry.shared.list.list.mapValues { options(of: $0) }
    }

    /// Writes `yaml` as the `.swiftlint.yml` of a fresh workspace and loads it the way an
    /// in-process lint of that workspace does.
    static func load(_ yaml: String) throws -> Outcome {
        SwiftLintInProcessActor.prepare()
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftLintConfigurationProbe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        try yaml.write(
            to: workspace.appendingPathComponent(Configuration.defaultFileName),
            atomically: true,
            encoding: .utf8
        )

        let configuration: Configuration
        do {
            // In the workspace, as a lint runs: SwiftLint's loader looks for the file there.
            configuration = try CurrentWorkingDirectory.$url.withValue(workspace) {
                try InProcessConfiguration.root(configPath: nil, workspacePath: workspace).configuration
            }
        } catch let InProcessConfigurationError.unreadable(_, reason) {
            return .rejected(reason: reason)
        }

        let base = workspace.standardizedFileURL.path + "/"
        func relative(_ url: URL) -> String {
            let path = url.standardizedFileURL.path
            return path.hasPrefix(base) ? String(path.dropFirst(base.count)) : path
        }
        return .accepted(Accepted(
            enabledRuleIds: Set(configuration.rules.map { type(of: $0).identifier }),
            included: configuration.includedPaths.map(relative),
            excluded: configuration.excludedPaths.map(relative),
            strict: configuration.strict,
            settings: Dictionary(uniqueKeysWithValues: configuration.rules.map { rule in
                (type(of: rule).identifier, rule.createConfigurationDescription().oneLiner())
            })
        ))
    }

    /// The identifiers of the rules SwiftLint runs on `file`, a Swift file in `workspace` whose
    /// `.swiftlint.yml` files are already written: the root configuration merged with the nested
    /// config SwiftLint's search finds for that file, each built as an in-process lint builds it.
    static func enabledRuleIds(for file: String, in workspace: URL) throws -> Set<String> {
        Set(try rules(for: file, in: workspace).map { type(of: $0).identifier })
    }

    /// The identifiers of the rules SwiftLint runs on `file`, and apart from them those of the custom rules that
    /// `custom_rules` runs for it. Its type is internal to SwiftLint, so this reads its cache description, a line
    /// of JSON for each custom rule that starts with its identifier.
    static func rulesAndCustomRules(
        for file: String,
        in workspace: URL
    ) throws -> (rules: Set<String>, customRules: Set<String>) {
        let rules = try rules(for: file, in: workspace)
        let customRules = try customRuleDescriptions(in: rules).map { line in
            let fields = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [Any]
            guard let identifier = fields?.first as? String else { throw CocoaError(.coderReadCorrupt) }
            return identifier
        }
        return (Set(rules.map { type(of: $0).identifier }), Set(customRules))
    }

    private static func customRuleDescriptions(in rules: [any Rule]) -> [String] {
        let description = rules.first { type(of: $0).identifier == "custom_rules" }
            .flatMap { ($0 as? any CacheDescriptionProvider)?.cacheDescription } ?? ""
        // `default_execution_mode` comes first, on a line of its own that isn't JSON.
        return description.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("default_execution_mode:") }
    }

    private static func rules(for file: String, in workspace: URL) throws -> [any Rule] {
        SwiftLintInProcessActor.prepare()
        return try CurrentWorkingDirectory.$url.withValue(workspace) {
            let (root, fileGraph) = try SwiftLintInProcessActor.withConfigurationCaches {
                try InProcessConfiguration.root(configPath: nil, workspacePath: workspace)
            }
            // Taken from SwiftLint's own file walk, so the nested-config search starts from the
            // file's folder spelled as a lint spells it.
            let files = root.lintableFiles(inPath: workspace, forceExclude: false, excludeByPrefix: false)
            guard let lintable = files.first(where: { $0.path?.path.hasSuffix("/" + file) == true }) else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: file])
            }
            // Checked first: SwiftLint would end the test process on a nested config it can't read.
            _ = try NestedConfigurations(for: [lintable], root: root, fileGraph: fileGraph)
            return SwiftLintInProcessActor.withConfigurationCaches { root.configuration(for: lintable) }.rules
        }
    }

    /// The root configuration's `included`, `excluded` and reporter, as SwiftLint builds it for a
    /// lint of `workspace`, whose configs are already written: from the workspace's
    /// `.swiftlint.yml` and the configs it pulls in.
    static func rootSettings(in workspace: URL) throws -> RootSettings {
        SwiftLintInProcessActor.prepare()
        return try CurrentWorkingDirectory.$url.withValue(workspace) {
            let (root, _) = try SwiftLintInProcessActor.withConfigurationCaches {
                try InProcessConfiguration.root(configPath: nil, workspacePath: workspace)
            }
            return RootSettings(
                included: root.includedPaths.map(\.standardizedFileURL.path),
                excluded: root.excludedPaths.map(\.standardizedFileURL.path),
                reporter: root.reporter,
                warningThreshold: root.warningThreshold,
                strict: root.strict,
                settings: Dictionary(uniqueKeysWithValues: root.rules.map { rule in
                    (type(of: rule).identifier, rule.createConfigurationDescription().oneLiner())
                }),
                customRules: customRuleDescriptions(in: root.rules).sorted()
            )
        }
    }
}
