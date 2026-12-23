import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// Rule Audit, for the project's files as the scenario has written them.
extension RuleStudioWorld {
    /// `Given the project's Swift files break these rules:`. The files are there too, for the audit to copy.
    func addSwiftFiles(_ added: [StandInSwiftLint.SwiftFile]) throws {
        let known = try requireKnownRules().map(\.id)
        for file in added {
            for rule in file.breaks where !known.contains(rule) {
                throw StepFailure("\(file.path) breaks \(rule), which isn't one of SwiftLint's rules here.")
            }
            try files.write("// Breaks: \(file.breaks.joined(separator: ", "))\n", to: file.path)
        }
        swiftFiles += added
    }

    /// What the audit says about every rule that is off, in the order SwiftLint has them.
    func audit() async throws -> [RuleImpactResult] {
        try requireNothingRefused()
        let rules = try requireKnownRules()
        guard !swiftFiles.isEmpty else {
            throw StepFailure("No Swift files yet: \"Given the project's Swift files break these rules:\" has them.")
        }
        // As the app does, which takes a file it can't read for an empty one.
        let config = (try? ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: files.config)) ?? .init()
        let off = rules.filter { !RuleEnablementResolver.isRuleEnabled($0, config: config) }
        let workspace = Workspace(path: files.project)
        let swiftLint = StandInSwiftLint(swiftFiles: swiftFiles, rules: rules)
        let results = try await ImpactSimulator(swiftLintCLI: swiftLint).simulateRules(
            ruleIds: off.map(\.id),
            workspace: workspace,
            baseConfigPath: workspace.configPath,
            classification: RuleClassification(
                optInRuleIds: Set(off.filter(\.isOptIn).map(\.id)),
                analyzerRuleIds: Set(off.filter(\.isAnalyzer).map(\.id))
            )
        ).results
        if let notCovered = swiftLint.notCovered { throw StepFailure(notCovered.localizedDescription) }
        return results
    }
}
