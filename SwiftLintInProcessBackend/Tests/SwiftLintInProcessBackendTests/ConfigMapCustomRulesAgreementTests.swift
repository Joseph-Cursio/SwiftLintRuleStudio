//
//  ConfigMapCustomRulesAgreementTests.swift
//  SwiftLintInProcessBackendTests
//
//  Which custom rules the Config Map shows as running in a folder, checked against the linked SwiftLint across a
//  parent config, the root config and a nested one that each define a custom rule (issue #265).
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
@Suite("The Config Map agrees with the linked SwiftLint about custom rules")
struct ConfigMapCustomRulesAgreementTests {
    private typealias Probe = SwiftLintConfigurationProbe
    typealias Listing = CustomRulesAgreementTests.Listing

    private static let registered = Set(Probe.registeredRules.map(\.id))
    private static let ruleKinds = RuleKinds(Probe.registeredRules.map { rule in
        Rule(
            id: rule.id,
            name: rule.id,
            description: "",
            category: .lint,
            isOptIn: rule.isOptIn,
            isAnalyzer: rule.isAnalyzer
        )
    })

    @Test(
        "A custom rule shows as on where SwiftLint runs it, and custom_rules where it runs any",
        arguments: Listing.allCases, Listing.allCases
    )
    func agreesWithSwiftLint(parent: Listing, own: Listing) throws {
        for nested in Listing.allCases {
            let (repository, workspace) = try ResolvedConfigReferencedAgreementTests.makeWorkspace(.init(
                name: "",
                files: [
                    "../team.yml": Self.yaml(parent, defining: "parent_rule"),
                    ".swiftlint.yml": "parent_config: ../team.yml\n" + Self.yaml(own, defining: "own_rule"),
                    "Sources/.swiftlint.yml": Self.yaml(nested, defining: "nested_rule"),
                ],
                chain: [],
                runs: false
            ))
            defer { try? FileManager.default.removeItem(at: repository) }
            for folder in ["Sources", ""] {
                let file = workspace.appending(path: folder).appending(path: "Probe.swift")
                try "let probe = 1\n".write(to: file, atomically: true, encoding: .utf8)
                try Self.check(folder, in: workspace, "parent \(parent), own \(own), nested \(nested), in \(folder)")
            }
        }
    }

    /// Beside `only_rules`, `analyzer_rules` turn rules on too, whatever their kind (issue #269).
    @Test("A file's row counts the rules SwiftLint runs", arguments: [
        "analyzer_rules: [unused_import]\n",
        "analyzer_rules: [force_cast, unused_import]\n",
        "analyzer_rules: [all]\n",
        "analyzer_rules: [custom_rules]\n",
        "analyzer_rules: [no_print]\n",
    ])
    func rowCountsRules(analyzerRules: String) throws {
        let (repository, workspace) = try ResolvedConfigReferencedAgreementTests.makeWorkspace(.init(
            name: "",
            files: [
                ".swiftlint.yml": "only_rules: [force_cast, todo]\n" + analyzerRules
                    + "custom_rules:\n  no_print: {regex: print}\n  no_dump: {regex: dump}\n",
            ],
            chain: [],
            runs: false
        ))
        defer { try? FileManager.default.removeItem(at: repository) }
        let probe = "\(workspace.lastPathComponent)/Probe.swift"
        try "let probe = 1\n".write(
            to: workspace.appending(path: "Probe.swift"), atomically: true, encoding: .utf8
        )
        let swiftLint = try Probe.rulesAndCustomRules(for: probe, in: workspace)
        let count = swiftLint.rules.subtracting(["custom_rules"]).union(swiftLint.customRules).count

        let rows = ConfigMapPresenter().treeRows(for: ConfigTreeDiscovery().discover(in: workspace))
        #expect(rows.map(\.badge) == ["only \(count) rules"])
    }

    private static func yaml(_ listing: Listing, defining customRule: String) -> String {
        listing.yaml + "custom_rules:\n  \(customRule):\n    regex: mark\n"
    }

    private static func check(_ folder: String, in workspace: URL, _ label: Comment) throws {
        // By the end of its path, which `Probe.swift` alone would share with the one in Sources.
        let probe = folder.isEmpty ? "\(workspace.lastPathComponent)/Probe.swift" : "\(folder)/Probe.swift"
        let swiftLint = try Probe.rulesAndCustomRules(for: probe, in: workspace)
        let tree = ConfigTreeDiscovery().discover(in: workspace)
        let resolved = ResolvedConfigurationEngine()
            .resolve(at: workspace.appending(path: folder), in: tree, ruleKinds: ruleKinds)
        let display = ConfigMapPresenter().display(for: resolved, in: tree)

        let shownOn = Set(display.ruleRows.filter { !$0.state.hasPrefix("off") }.map(\.id))
        let shownOff = Set(display.ruleRows.map(\.id)).subtracting(shownOn)
        #expect(shownOn.subtracting(registered).isSubset(of: swiftLint.customRules), label)
        #expect(shownOff.isDisjoint(with: swiftLint.customRules), label)
        guard let only = resolved.onlyRules else {
            #expect(shownOff.contains("custom_rules") != swiftLint.rules.contains("custom_rules"), label)
            return
        }
        #expect(only.customRules == swiftLint.customRules, label)
        #expect(swiftLint.customRules.isSubset(of: shownOn), label)
        #expect(shownOn.contains("custom_rules") == !swiftLint.customRules.isEmpty, label)
        #expect(only.count == swiftLint.rules.subtracting(["custom_rules"]).union(swiftLint.customRules).count, label)
    }
}
