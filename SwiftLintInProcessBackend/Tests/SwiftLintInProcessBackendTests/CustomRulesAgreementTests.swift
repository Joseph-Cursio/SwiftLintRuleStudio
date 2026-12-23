//
//  CustomRulesAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  `custom_rules` stands for rules that have names of their own, and beneath an `only_rules` SwiftLint goes by
//  those names. What the app shows for `custom_rules`, and what turning it on or off does, checked against the
//  linked SwiftLint across linked configs that each define a custom rule (issue #221).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("The state of custom_rules, and turning it on or off, agree with the linked SwiftLint")
struct CustomRulesAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe

    /// One of the three configs. Each defines a custom rule with the config's own name.
    enum Position: String, Sendable {
        case parent, own, child
    }

    /// What one config's lists say about custom rules.
    enum Listing: String, CaseIterable, Sendable {
        case nothing, customRulesOff, customRulesOn, parentsRuleOff, parentsRuleOn, ownRuleOn
        case onlyCustomRules, onlyParentsRule, onlyOthers

        /// Those worth trying in the child config, which nothing is merged after.
        static let ofChild: [Self] = [.nothing, .customRulesOff, .customRulesOn, .parentsRuleOn, .onlyCustomRules]

        var yaml: String {
            switch self {
            case .nothing: ""
            case .customRulesOff: "disabled_rules: [custom_rules]\n"
            case .customRulesOn: "opt_in_rules: [custom_rules]\n"
            case .parentsRuleOff: "disabled_rules: [parent_rule]\n"
            case .parentsRuleOn: "opt_in_rules: [parent_rule]\n"
            case .ownRuleOn: "opt_in_rules: [own_rule]\n"
            case .onlyCustomRules: "only_rules: [colon, custom_rules]\n"
            case .onlyParentsRule: "only_rules: [colon, parent_rule]\n"
            case .onlyOthers: "only_rules: [colon]\n"
            }
        }
    }

    private static let customRules = Rule(
        id: "custom_rules", name: "Custom Rules", description: "", category: .style, isOptIn: false
    )

    private static func yaml(_ listing: Listing, _ position: Position) -> String {
        listing.yaml + "custom_rules:\n  \(position.rawValue)_rule:\n    regex: mark\n"
    }

    @Test(
        "The app shows whether custom rules run, and a toggle starts them or stops them all",
        arguments: Listing.allCases, Listing.allCases
    )
    func agreesWithSwiftLint(parent: Listing, own: Listing) throws {
        for child in Listing.ofChild {
            let label: Comment = "parent \(parent), own \(own), child \(child)"
            let (repository, workspace) = try ResolvedConfigReferencedAgreementTests.makeWorkspace(.init(
                name: "",
                files: [
                    "../team.yml": Self.yaml(parent, .parent),
                    ".swiftlint.yml": "parent_config: ../team.yml\nchild_config: strict.yml\n" + Self.yaml(own, .own),
                    "strict.yml": Self.yaml(child, .child),
                ],
                chain: [],
                runs: false
            ))
            defer { try? FileManager.default.removeItem(at: repository) }
            let file = workspace.appending(path: ".swiftlint.yml")
            func running() throws -> (rules: Set<String>, customRules: Set<String>) {
                try Probe.rulesAndCustomRules(for: "Sources/Probe.swift", in: workspace)
            }
            func isShownOn(_ config: YAMLConfig) -> Bool {
                RuleEnablementResolver.isRuleEnabled(Self.customRules, config: config)
            }

            let before = try running()
            let config = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
            #expect(isShownOn(config) == !before.customRules.isEmpty, label)
            #expect(config.ruleListSequence.customRulesThatRun == before.customRules, label)

            let turningOn = before.customRules.isEmpty
            var changed = config
            if turningOn {
                changed.turnOnRule("custom_rules", kind: .standard)
            } else {
                try changed.turnOffRules(["custom_rules"]) { _ in .standard }
            }
            let isRefused = (try? config.checkLinkedConfigs(allow: [Self.customRules], enabled: turningOn)) == nil
            let overruled = changed.overruledByLinkedConfigs([Self.customRules], enabled: turningOn)
            #expect(overruled.isEmpty != isRefused, label)

            try YAMLConfigurationEngine.save(changed, to: file, createBackup: false)
            let after = try running()
            #expect(after.customRules.isEmpty == (isRefused ? turningOn : !turningOn), label)
            #expect(after.rules.subtracting(["custom_rules"]) == before.rules.subtracting(["custom_rules"]), label)
            let reread = try ConfigTreeDiscovery.loadConfigKnowingLinkedRules(at: file)
            #expect(reread.ruleListSequence.customRulesThatRun == after.customRules, label)

            let changes = ConfigChangeSummary(from: config, to: reread, knownRules: [Self.customRules])
            let started = Set(changes.turnedOn).subtracting(["custom_rules"])
            let stopped = Set(changes.turnedOff).subtracting(["custom_rules"])
            #expect(started.isSubset(of: after.customRules.subtracting(before.customRules)), label)
            #expect(stopped.isSubset(of: before.customRules.subtracting(after.customRules)), label)
        }
    }
}
