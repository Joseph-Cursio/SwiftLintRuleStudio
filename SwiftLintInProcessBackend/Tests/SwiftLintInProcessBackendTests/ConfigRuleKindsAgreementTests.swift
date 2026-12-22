//
//  ConfigRuleKindsAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  `all` in a rule list, and settings for rules that have to be opted in, checked against the linked SwiftLint.
//  Both take a rule's kind to read, which the Config Map didn't know (#255).
//

import Foundation
import SwiftLintRuleStudioCore
import Testing

/// Core is built with `.defaultIsolation(MainActor.self)`, so the suite runs on the main actor.
@MainActor
@Suite("The Config Map reads all, and settings on their own, as the linked SwiftLint does")
struct ConfigRuleKindsAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe

    /// The lists of one config. `todo` is on by default, `empty_count` is opt-in and `unused_import` an analyzer rule.
    nonisolated static let lists = [
        "strict: false\n",
        "disabled_rules: [todo, empty_count, unused_import]\n",
        "disabled_rules: [all]\n",
        "opt_in_rules: [empty_count]\n",
        "opt_in_rules: [all]\n",
        "analyzer_rules: [all]\n",
        "analyzer_rules: [all, empty_count, todo]\n",
        "opt_in_rules: [all, unused_import]\nanalyzer_rules: [all]\n",
        "opt_in_rules: [all]\nanalyzer_rules: [all]\ndisabled_rules: [empty_count, unused_import]\n",
        "only_rules: [force_cast]\n",
        "only_rules: [all, force_cast]\n",
        "only_rules: [force_cast]\nanalyzer_rules: [all]\n",
    ]
    nonisolated private static let settings = "todo: error\nempty_count: error\nunused_import:\n  severity: error\n"

    private static let registry: [Rule] = Probe.registeredRules.map {
        Rule(
            id: $0.id,
            name: $0.id,
            description: "",
            category: .lint,
            isOptIn: $0.isOptIn,
            isAnalyzer: $0.isAnalyzer
        )
    }

    private static let probes = registry.map {
        RuleProbe(ruleIdentifier: $0.id, isOptIn: $0.isOptIn, triggeringSource: "")
    }

    @Test("Each rule is on in the map exactly where SwiftLint runs it", arguments: lists, ConfigPairing.allCases)
    func mapAgreesWithSwiftLint(first: String, pairing: ConfigPairing) async throws {
        for second in Self.lists {
            let label: Comment = "\(first)then \(second)"
            let files = pairing.files(.init(name: "", first: Self.settings + first, second: second, runs: false))
            let workspace = try ConfigAnalyzerRulesAgreementTests.makeWorkspace(files)
            defer { try? FileManager.default.removeItem(at: workspace) }
            let swiftLintRuns = try Probe.enabledRuleIds(for: "Sub/Probe.swift", in: workspace)

            let tree = ConfigTreeDiscovery().discover(in: workspace)
            let resolved = ResolvedConfigurationEngine().resolve(
                at: workspace.appending(path: "Sub", directoryHint: .isDirectory),
                in: tree,
                ruleKinds: RuleKinds(Self.registry)
            )
            let harness = ConfigVerificationHarness { probe, _ in swiftLintRuns.contains(probe.ruleIdentifier) }
            let report = try await harness.verify(resolved, probes: Self.probes)
            #expect(report.divergences.map(\.ruleIdentifier).isEmpty, label)

            let rows = ConfigMapPresenter().display(for: resolved, in: tree).ruleRows
            let misread = rows.filter { $0.state.hasPrefix("off") == swiftLintRuns.contains($0.id) }
            #expect(misread.map { "\($0.id): \($0.state)" }.isEmpty, label)
            // No rule that a list had to turn on is missing.
            let optedIn = swiftLintRuns.intersection(Self.registry.filter(\.isOptIn).map(\.id))
            #expect(optedIn.subtracting(rows.map(\.id)).isEmpty, label)
        }
    }
}
