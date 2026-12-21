//
//  RuleListsSwiftLintAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  Issue #83, end to end: Core's reading and repair of a config's rule lists, checked
//  against the SwiftLint the app links rather than against Core's own model of it.
//

import Foundation
import SwiftLintRuleStudioCore
import Testing

/// Core answers three questions about a `.swiftlint.yml`'s rule lists without asking
/// SwiftLint: will SwiftLint reject the file (`hasOnlyRulesConflict`), how to rewrite it so
/// SwiftLint accepts it (`normalizedRuleLists()`), and which rules it turns on
/// (`RuleEnablementResolver`). Issue #83 was the app saving `only_rules` beside
/// `opt_in_rules`, which SwiftLint rejects wholesale — `included` and `excluded` with it.
/// Each test puts one of Core's answers next to SwiftLint's own, through
/// ``SwiftLintConfigurationProbe``.
///
/// Default-mode cases steer clear of resolver divergences that predate #83 and have nothing
/// to do with `only_rules`: `all`, an analyzer rule under `opt_in_rules`, and `enabled: false`
/// mappings. A rule in both `opt_in_rules` and `disabled_rules` was one, until the resolver
/// learned that `disabled_rules` wins; a case now pins it.
///
/// Core is built with `.defaultIsolation(MainActor.self)`, so the suite runs on the main actor.
@MainActor
@Suite("Rule lists agree with the linked SwiftLint (issue #83)")
struct RuleListsSwiftLintAgreementTests {
    private typealias Config = YAMLConfigurationEngine.YAMLConfig
    private typealias Probe = SwiftLintConfigurationProbe
    typealias Case = RuleListsAgreementCases.Case

    /// What SwiftLint says when it rejects `only_rules` beside `opt_in_rules` or
    /// `disabled_rules`. The probe reports the error as described, quotes escaped, so this
    /// matches the words around them.
    private static let rulesModeRejection = ["cannot be used in combination with", "only_rules"]

    /// SwiftLint's registered rules as the app models them, each classified by the protocols
    /// its type conforms to. Analyzer rules are opt-in as well, as `swiftlint rules` reports them.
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

    // MARK: - Tests

    @Test("The comparison draws on standard, opt-in and analyzer rules")
    func registryCoversEveryKind() {
        let analyzerIds = Set(Self.registry.filter(\.isAnalyzer).map(\.id))
        let optInIds = Set(Self.registry.filter(\.isOptIn).map(\.id))
        #expect(!analyzerIds.isEmpty)
        #expect(optInIds.count > analyzerIds.count)
        #expect(optInIds.count < Self.registry.count)
        #expect(analyzerIds.isSubset(of: optInIds), "AnalyzerRule refines OptInRule")
    }

    @Test(
        "hasOnlyRulesConflict is true exactly when SwiftLint rejects the file",
        arguments: RuleListsAgreementCases.all
    )
    func conflictMatchesSwiftLint(_ testCase: Case) throws {
        let config = try YAMLConfigurationEngine.parse(testCase.yaml)
        let rejection = try Probe.load(testCase.yaml).rejectionReason

        #expect((rejection != nil) == testCase.rejected, "SwiftLint: \(rejection ?? "accepted")")
        #expect(config.hasOnlyRulesConflict == (rejection != nil))
        if let rejection {
            let isRulesMode = Self.rulesModeRejection.allSatisfy { rejection.contains($0) }
            #expect(isRulesMode, "rejected for another reason: \(rejection)")
        }
    }

    @Test(
        "SwiftLint accepts the repaired file, with included, excluded and rule settings intact",
        arguments: RuleListsAgreementCases.all
    )
    func repairIsAccepted(_ testCase: Case) throws {
        let repairedYAML = try YAMLConfigurationEngine.serialize(
            YAMLConfigurationEngine.parse(testCase.yaml).normalizedRuleLists()
        )
        let outcome = try Probe.load(repairedYAML)
        let accepted = try #require(
            outcome.accepted,
            "SwiftLint rejected the repair: \(outcome.rejectionReason ?? "")\n\(repairedYAML)"
        )

        #expect(accepted.included == testCase.included)
        #expect(accepted.excluded == testCase.excluded)
        #expect(accepted.strict == testCase.strict)
        for (ruleId, fragment) in testCase.settings {
            let settings = accepted.settings[ruleId]
            #expect(settings?.contains(fragment) == true, "\(ruleId): \(settings ?? "not enabled")")
        }
        let reread = try YAMLConfigurationEngine.parse(repairedYAML)
        #expect(ConfigRuleListsProblem(reread) == nil, "\(repairedYAML)")
    }

    @Test(
        "SwiftLint runs exactly the rules the resolver reports on",
        arguments: RuleListsAgreementCases.all
    )
    func resolverMatchesSwiftLint(_ testCase: Case) throws {
        let config = try YAMLConfigurationEngine.parse(testCase.yaml)
        let repairedYAML = try YAMLConfigurationEngine.serialize(config.normalizedRuleLists())
        let repaired = try #require(try Probe.load(repairedYAML).accepted, "\(repairedYAML)").enabledRuleIds

        let registeredIds = Set(Self.registry.map(\.id))
        #expect(testCase.expected.ids.isSubset(of: registeredIds), "the case names unregistered ids")
        switch testCase.expected {
        case let .exactly(ids):
            #expect(repaired == ids)

        case let .defaultMode(enabled, disabled):
            #expect(enabled.subtracting(repaired).isEmpty, "expected on: \(enabled.subtracting(repaired).sorted())")
            #expect(disabled.isDisjoint(with: repaired), "expected off: \(disabled.intersection(repaired).sorted())")
        }

        // The toggles for the file as loaded: the resolver reads it as the repair will write it.
        expectAgreement(
            resolver: enabledIds(under: config),
            swiftLint: repaired,
            "as written, against SwiftLint on the repair"
        )
        // The repaired file, read back after a save.
        let reread = try YAMLConfigurationEngine.parse(repairedYAML)
        expectAgreement(resolver: enabledIds(under: reread), swiftLint: repaired, "repaired, read back")
        // A file SwiftLint accepts as written must also match SwiftLint's reading of that file.
        if let asWritten = try Probe.load(testCase.yaml).accepted {
            expectAgreement(resolver: enabledIds(under: config), swiftLint: asWritten.enabledRuleIds, "as written")
        }
    }

    /// SwiftLint runs its default rules for a file it rejects, so those are what a repair changes (issue #175).
    @Test(
        "The change summary of a repair is the difference between SwiftLint's default rules and the repaired file's",
        arguments: RuleListsAgreementCases.all.filter(\.rejected)
    )
    func repairSummaryMatchesSwiftLint(_ testCase: Case) throws {
        let config = try YAMLConfigurationEngine.parse(testCase.yaml)
        let repairedYAML = try YAMLConfigurationEngine.serialize(config.normalizedRuleLists())
        let before = try #require(try Probe.load("reporter: xcode\n").accepted).enabledRuleIds
        let after = try #require(try Probe.load(repairedYAML).accepted, "\(repairedYAML)").enabledRuleIds

        let changes = ConfigChangeSummary(
            from: config,
            to: try YAMLConfigurationEngine.parse(repairedYAML),
            knownRules: Self.registry
        )

        // SwiftLint counts `custom_rules` as running even when no custom rule is defined, so the summary leaves it out.
        #expect(changes.turnedOn == after.subtracting(before).sorted())
        #expect(changes.turnedOff == before.subtracting(after).subtracting(["custom_rules"]).sorted())
    }

    // MARK: - Helpers

    private func enabledIds(under config: Config) -> Set<String> {
        Set(Self.registry.filter { RuleEnablementResolver.isRuleEnabled($0, config: config) }.map(\.id))
    }

    private func expectAgreement(
        resolver: Set<String>,
        swiftLint: Set<String>,
        _ label: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(
            resolver.subtracting(swiftLint).isEmpty,
            "\(label): the resolver says on, SwiftLint doesn't run: \(resolver.subtracting(swiftLint).sorted())",
            sourceLocation: sourceLocation
        )
        #expect(
            swiftLint.subtracting(resolver).isEmpty,
            "\(label): SwiftLint runs, the resolver says off: \(swiftLint.subtracting(resolver).sorted())",
            sourceLocation: sourceLocation
        )
    }
}
