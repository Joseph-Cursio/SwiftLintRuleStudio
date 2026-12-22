//
//  ConfigAnalyzerRulesAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  `analyzer_rules` in one config against `disabled_rules` in another, checked against the
//  linked SwiftLint. It reads `analyzer_rules` as opt-ins (`RulesMode.init`), whatever the kind
//  of the rules in them, so the last config to name a rule in either list decides. Core's
//  `ResolvedConfigurationEngine`, which the Config Map and its verification read, must agree.
//

import Foundation
import SwiftLintRuleStudioCore
import Testing

/// Two configs that name the same rules, and whether SwiftLint runs those rules under both.
struct AnalyzerRulesCase: Sendable, CustomTestStringConvertible {
    let name: String
    let first: String
    let second: String
    let runs: Bool

    var testDescription: String { name }
}

/// How the second config comes to apply after the first.
enum ConfigPairing: CaseIterable, Sendable {
    /// The first is the root config, the second the config of a folder.
    case nested
    /// The first is the root config, the second its `child_config`.
    case childConfig
    /// The second is the root config, the first its `parent_config`.
    case parentConfig

    func files(_ testCase: AnalyzerRulesCase) -> [String: String] {
        switch self {
        case .nested:
            [".swiftlint.yml": testCase.first, "Sub/.swiftlint.yml": testCase.second]

        case .childConfig:
            [".swiftlint.yml": testCase.first + "child_config: other.yml\n", "other.yml": testCase.second]

        case .parentConfig:
            [".swiftlint.yml": testCase.second + "parent_config: other.yml\n", "other.yml": testCase.first]
        }
    }
}

/// Before, a rule one config disabled stayed off in the resolved configuration when a config
/// after it listed the rule under `analyzer_rules`, though SwiftLint ran it (#179).
///
/// Core is built with `.defaultIsolation(MainActor.self)`, so the suite runs on the main actor.
@MainActor
@Suite("analyzer_rules across configs agree with the linked SwiftLint")
struct ConfigAnalyzerRulesAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe

    typealias Case = AnalyzerRulesCase

    /// An analyzer rule, an opt-in one and one SwiftLint runs by default.
    nonisolated private static let rules: Set<String> = ["unused_import", "empty_count", "todo"]
    nonisolated private static let names = "[unused_import, empty_count, todo]\n"
    nonisolated private static let analyzer = "analyzer_rules: " + names
    nonisolated private static let disabled = "disabled_rules: " + names
    nonisolated private static let optIn = "opt_in_rules: " + names

    nonisolated static let cases: [Case] = [
        Case(name: "analyzer_rules after disabled_rules", first: disabled, second: analyzer, runs: true),
        Case(name: "disabled_rules after analyzer_rules", first: analyzer, second: disabled, runs: false),
        Case(name: "both lists after disabled_rules", first: disabled, second: analyzer + disabled, runs: false),
        Case(name: "analyzer_rules after both lists", first: analyzer + disabled, second: analyzer, runs: true),
        Case(name: "analyzer_rules after opt_in_rules", first: optIn, second: analyzer, runs: true),
        Case(name: "opt_in_rules after both lists", first: analyzer + disabled, second: optIn, runs: true),
        Case(name: "analyzer_rules alone", first: "strict: false\n", second: analyzer, runs: true),
        Case(
            name: "analyzer_rules after disabled_rules, by the rule's alias",
            first: "disabled_rules: [unused_import, empty_count, todo, shorthand_optional_binding]\n",
            second: "analyzer_rules: [unused_import, empty_count, todo, if_let_shadowing]\n",
            runs: true
        ),
        Case(
            name: "analyzer_rules after only_rules",
            first: "only_rules: [force_cast]\n",
            second: analyzer,
            runs: true
        ),
    ]

    /// One probe per rule SwiftLint has registered, for the harness to ask about.
    private static let probes: [RuleProbe] = Probe.registeredRules.map {
        RuleProbe(ruleIdentifier: $0.id, isOptIn: $0.isOptIn, triggeringSource: "")
    }

    @Test(
        "The resolved configuration runs exactly what SwiftLint runs",
        arguments: cases, ConfigPairing.allCases
    )
    func resolvedConfigurationAgreesWithSwiftLint(_ testCase: Case, pairing: ConfigPairing) async throws {
        let workspace = try Self.makeWorkspace(pairing.files(testCase))
        defer { try? FileManager.default.removeItem(at: workspace) }

        let swiftLintRuns = try Probe.enabledRuleIds(for: "Sub/Probe.swift", in: workspace)
        #expect(swiftLintRuns.intersection(Self.rules) == (testCase.runs ? Self.rules : []))

        let tree = ConfigTreeDiscovery().discover(in: workspace)
        let resolved = ResolvedConfigurationEngine().resolve(
            at: workspace.appending(path: "Sub", directoryHint: .isDirectory),
            in: tree
        )
        #expect(resolved.layerChain.count == 2)
        // SwiftLint's merged configuration answers for every rule here, in place of a probe lint.
        let harness = ConfigVerificationHarness { probe, _ in swiftLintRuns.contains(probe.ruleIdentifier) }
        let report = try await harness.verify(resolved, probes: Self.probes)
        #expect(report.divergences.isEmpty, "\(report.divergences.map(\.ruleIdentifier))")

        // The Config Map has a row for each rule the configs name, off exactly where SwiftLint skips it.
        let rows = ConfigMapPresenter().display(for: resolved, in: tree).ruleRows
        #expect(Self.rules.isSubset(of: rows.map(\.id)))
        let misread = rows.filter { $0.state.hasPrefix("off") == swiftLintRuns.contains($0.id) }
        #expect(misread.isEmpty, "\(misread.map { "\($0.id): \($0.state)" })")
    }

    private static func makeWorkspace(_ files: [String: String]) throws -> URL {
        let workspace = FileManager.default.temporaryDirectory
            .appending(path: "AnalyzerRulesAgreement-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: workspace.appending(path: "Sub", directoryHint: .isDirectory),
            withIntermediateDirectories: true
        )
        for (name, content) in files.merging(["Sub/Probe.swift": "let probe = 1\n"], uniquingKeysWith: { $1 }) {
            try content.write(to: workspace.appending(path: name), atomically: true, encoding: .utf8)
        }
        return workspace
    }
}
