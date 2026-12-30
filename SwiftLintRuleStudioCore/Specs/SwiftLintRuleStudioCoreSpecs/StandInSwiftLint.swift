import Foundation
import SwiftLintCLISeam
import SwiftLintRuleStudioCore

/// Takes SwiftLint's place in Rule Audit, which counts what SwiftLint reports for the audit's copy of the project, and
/// in an analysis, whose report the scenario gives. It also prints a rule's options, which the scenario gives too.
///
/// For the audit it holds what the project's Swift files break, and finds it where the configs in that copy run the
/// rule. It reads them as the Config Map does. That the Config Map and Rule Audit agree with SwiftLint has tests of its
/// own (see Specs/README.md).
@MainActor
final class StandInSwiftLint: SwiftLintCLIProtocol {
    nonisolated struct SwiftFile: Sendable {
        /// From the project's folder.
        let path: String
        /// A rule's name for each violation.
        let breaks: [String]
    }

    /// SwiftLint stops for the whole project at a config it can't use, once it lints a file that config applies to.
    nonisolated private struct Stop: LocalizedError, ConfigurationFileError {
        let configurationFile: URL?
        var errorDescription: String? { "SwiftLint stopped on \(configurationFile?.path ?? "a config")." }
    }

    /// Something SwiftLint does and this doesn't. The app would show it as a simulation or an analysis that failed, so
    /// the step that asks for one fails with it instead: see ``notCovered``.
    nonisolated struct NotCovered: LocalizedError {
        let what: String
        var errorDescription: String? { "The specs' stand-in for SwiftLint doesn't do \(what)." }
    }

    let swiftFiles: [SwiftFile]
    let rules: [SwiftLintRuleStudioCore.Rule]
    /// What an analysis reports, as JSON. Without it, an analysis fails.
    var report: Data?
    /// Whether an analysis reports what the project's files break under its configs, instead of `report`.
    var lintsProject = false
    /// What `swiftlint rules` prints for a rule, by the rule's name.
    var ruleDetails: [String: String] = [:]
    /// What `swiftlint generate-docs` writes for a rule, by the rule's name.
    var ruleDocs: [String: String] = [:]
    /// What the app asked for in vain, if anything.
    private(set) var notCovered: NotCovered?

    init(swiftFiles: [SwiftFile], rules: [SwiftLintRuleStudioCore.Rule]) {
        self.swiftFiles = swiftFiles
        self.rules = rules
    }

    func executeSimulationLintCommand(workspacePath: URL, onlyRule: String?) throws -> Data {
        try JSONSerialization.data(withJSONObject: violations(in: workspacePath, onlyRule: onlyRule))
    }

    /// The violations SwiftLint would report, keeping what this can't do in ``notCovered``.
    private func violations(in workspacePath: URL, onlyRule: String?) throws -> [[String: String]] {
        do {
            return try foundViolations(in: workspacePath, onlyRule: onlyRule)
        } catch let error as NotCovered {
            notCovered = error
            throw error
        }
    }

    private func foundViolations(in workspacePath: URL, onlyRule: String?) throws -> [[String: String]] {
        let tree = ConfigTreeDiscovery().discover(in: workspacePath)
        let ignoresPaths = try dropsRootConfig(in: workspacePath)
        var violations: [[String: String]] = []
        for swiftFile in swiftFiles {
            let file = workspacePath.appendingPathComponent(swiftFile.path)
            let config = ResolvedConfigurationEngine().resolve(forFile: file, in: tree, ruleKinds: RuleKinds(rules))
            // The audit's copy may leave an excluded file out.
            guard FileManager.default.fileExists(atPath: file.path),
                  try ignoresPaths || lints(swiftFile, under: config) else { continue }
            try stopIfUnusable(config, in: tree)
            let running = rules.filter { rule in
                guard let onlyRule else { return runs(rule, under: config) }
                // `--only-rule` overrides every list but a folder's `disabled_rules`, a folder's `only_rules` included.
                return rule.id == onlyRule && config.disablingLayer(for: rule.id) == nil
            }
            let found = swiftFile.breaks.filter(running.map(\.id).contains)
            violations += found.map { ["file": file.path, "rule_id": $0, "severity": "Warning", "reason": $0] }
        }
        return violations
    }

    /// Whether SwiftLint drops the copy's .swiftlint.yml, and the paths it excludes, though the project's own is fine:
    /// it takes one file named as both parent and child for a circle, also when that file is missing.
    private func dropsRootConfig(in folder: URL) throws -> Bool {
        let file = folder.appendingPathComponent(".swiftlint.yml")
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        let references = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").compactMap { line in
            ["parent_config: ", "child_config: "].first(where: line.hasPrefix).map { line.dropFirst($0.count) }
        }
        return Set(references).count < references.count
    }

    private func lints(_ swiftFile: SwiftFile, under config: ResolvedConfiguration) throws -> Bool {
        func holds(_ entry: String) throws -> Bool {
            guard entry.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[{")) == nil else {
                throw NotCovered(what: "patterns, such as \(entry)")
            }
            return swiftFile.path == entry || swiftFile.path.hasPrefix(entry + "/")
        }
        guard try !config.excluded.contains(where: { try holds($0.value) }) else { return false }
        return try config.included.isEmpty || config.included.contains { try holds($0.value) }
    }

    private func stopIfUnusable(_ config: ResolvedConfiguration, in tree: ConfigTree) throws {
        guard let nearest = config.layerChain.last, !nearest.isRoot,
              let nested = tree.configs.first(where: { $0.id == nearest.id }) else { return }
        let keys = nested.config?.keyOrder ?? []
        guard !nested.failsInSwiftLint, nested.config.flatMap(ConfigRuleListsProblem.init) != .onlyRulesConflict,
              Set(keys.map(SwiftLintDeprecations.currentName)).count == keys.count else {
            throw Stop(configurationFile: nested.configPath)
        }
    }

    private func runs(_ rule: SwiftLintRuleStudioCore.Rule, under config: ResolvedConfiguration) -> Bool {
        if let onlyRules = config.onlyRules { return onlyRules.contains(rule.id) }
        let isOptedIn = (config.optInRules + config.analyzerRules).contains { $0.identifier == rule.id }
        return config.disablingLayer(for: rule.id) == nil && (isOptedIn || !rule.isOptIn)
    }

    // MARK: - What Rule Audit doesn't ask for

    func detectSwiftLintPath() throws -> URL { throw NotCovered(what: "a search for the command") }
    func getVersion() throws -> String { throw NotCovered(what: "versions") }
    func executeRulesCommand() throws -> Data { throw NotCovered(what: "the list of rules") }
    func executeRuleDetailCommand(ruleId: String) throws -> Data {
        guard let details = ruleDetails[ruleId] else { throw NotCovered(what: "the details of \(ruleId)") }
        return Data(details.utf8)
    }
    func generateDocsForRule(ruleId: String) throws -> String {
        guard let docs = ruleDocs[ruleId] else { throw NotCovered(what: "the documentation of \(ruleId)") }
        return docs
    }
    func executeLintCommand(configPath _: URL?, workspacePath: URL) throws -> Data {
        guard !lintsProject else {
            // An analysis also needs a place for each. Which line it is doesn't matter to a count.
            let found = try violations(in: workspacePath, onlyRule: nil).enumerated().map { index, violation in
                (violation as [String: Any]).merging(["line": 1, "character": index + 1]) { first, _ in first }
            }
            return try JSONSerialization.data(withJSONObject: found)
        }
        guard let report else { throw Stop(configurationFile: nil) }
        return report
    }
}
