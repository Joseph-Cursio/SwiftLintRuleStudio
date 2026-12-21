//
//  LinkedRuleListsAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  Whether a rule runs also depends on the configs the file pulls in with `parent_config` and
//  `child_config`. What the app shows, and what turning the rule on or off then does, checked
//  against the linked SwiftLint for every way three configs can list a rule (issue #215).
//

import Foundation
import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("A rule's state, and turning it on or off, agree with the linked SwiftLint across linked configs")
struct LinkedRuleListsAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe

    /// What one config says about the rule.
    enum Listing: String, CaseIterable, Sendable {
        /// `otherList` is `analyzer_rules` for an opt-in rule and `opt_in_rules` for an analyzer rule; `all` is
        /// under both.
        case nothing, disabled, turnedOn, otherList, all, only, onlyOthers

        @MainActor
        func yaml(_ rule: Rule) -> String {
            switch self {
            case .nothing: ""
            case .disabled: "disabled_rules:\n  - \(rule.id)\n"
            case .turnedOn: "\(rule.isAnalyzer ? "analyzer_rules" : "opt_in_rules"):\n  - \(rule.id)\n"
            case .otherList: "\(rule.isAnalyzer ? "opt_in_rules" : "analyzer_rules"):\n  - \(rule.id)\n"
            case .all: "opt_in_rules:\n  - all\nanalyzer_rules:\n  - all\n"
            case .only: "only_rules:\n  - \(rule.id)\n  - colon\n"
            case .onlyOthers: "only_rules:\n  - colon\n  - comma\n"
            }
        }

        /// Whether it says if the rule runs.
        @MainActor
        func decides(_ rule: Rule) -> Bool {
            self != .nothing && (self != .all || rule.isOptIn)
        }
    }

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

    private static func swiftLintRuns(in workspace: URL) throws -> Set<String> {
        try Probe.enabledRuleIds(for: "Sources/Probe.swift", in: workspace)
    }

    private static func appShowsOn(_ config: YAMLConfig) -> Set<String> {
        Set(registry.filter { RuleEnablementResolver.isRuleEnabled($0, config: config) }.map(\.id))
    }

    @Test(
        "The app shows the rules SwiftLint runs, and a toggle changes that rule alone",
        arguments: ["identifier_name", "empty_count", "unused_import"], Listing.allCases
    )
    func agreesWithSwiftLint(ruleId: String, parent: Listing) throws {
        let rule = try #require(Self.registry.first { $0.id == ruleId })
        for own in Listing.allCases {
            for child in Listing.allCases {
                let label: Comment = "parent \(parent), own \(own), child \(child)"
                let (repository, workspace) = try ResolvedConfigReferencedAgreementTests.makeWorkspace(.init(
                    name: "",
                    files: [
                        "../team.yml": parent.yaml(rule),
                        ".swiftlint.yml": "parent_config: ../team.yml\nchild_config: strict.yml\n" + own.yaml(rule),
                        "strict.yml": child.yaml(rule),
                    ],
                    chain: [],
                    runs: false
                ))
                defer { try? FileManager.default.removeItem(at: repository) }
                let file = workspace.appending(path: ".swiftlint.yml")

                let before = try Self.swiftLintRuns(in: workspace)
                var config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
                #expect(Self.appShowsOn(config) == before, label)

                let turningOn = !before.contains(ruleId)
                if turningOn {
                    config.turnOnRule(ruleId, kind: RuleListKind(rule))
                } else {
                    try config.turnOffRules([ruleId]) { _ in RuleListKind(rule) }
                }
                let isRefused = (try? config.checkLinkedConfigs(allow: [rule], enabled: turningOn)) == nil
                #expect(isRefused == child.decides(rule), label)

                try YAMLConfigurationEngine.save(config, to: file, createBackup: false)
                let after = try Self.swiftLintRuns(in: workspace)
                #expect(after == (isRefused ? before : before.symmetricDifference([ruleId])), label)
                let reread = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
                #expect(Self.appShowsOn(reread) == after, label)
            }
        }
    }
}
