//
//  RuleRegistryConfiguredStateTests.swift
//  SwiftLintRuleStudioTests
//
//  A rule stays as the configuration has it, whatever the registry takes in afterwards. SwiftLint and the cache
//  know only a rule's default.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct RuleRegistryConfiguredStateTests {

    private static let optedIn = "opted_in"
    private static let disabled = "turned_off"

    /// A default rule the configuration turns off, and an opt-in rule it turns on.
    private let rules = [
        Rule(id: optedIn, name: "Loading...", description: "", category: .style, isOptIn: true),
        Rule(id: disabled, name: "Loading...", description: "", category: .style, isOptIn: false, isEnabled: true),
    ]

    private var config: YAMLConfigurationEngine.YAMLConfig {
        var lists = YAMLConfigurationEngine.YAMLConfig()
        lists.optInRules = [Self.optedIn]
        lists.disabledRules = [Self.disabled]
        return lists
    }

    /// `count` default rules as `swiftlint rules` lists them, with `rules` first and last.
    private func table(fillers count: Int) -> Data {
        func row(_ identifier: String, optIn: Bool) -> String {
            "| \(identifier) | \(optIn ? "yes" : "no") | no | no | style | no | no | warning |"
        }
        let fillers = (0..<count).map { row("filler_\($0)", optIn: false) }
        let lines = [row(Self.optedIn, optIn: true)] + fillers + [row(Self.disabled, optIn: false)]
        return Data(lines.joined(separator: "\n").utf8)
    }

    private func makeRegistry(
        listing table: Data? = nil,
        cached: [Rule] = [],
        failing: Bool = false
    ) async -> (registry: RuleRegistry, cache: MockCacheManager) {
        let swiftLint = MockSwiftLintCLIActor(shouldFail: failing, mockRulesData: table)
        await swiftLint.setGenerateDocsHandler { _ in "" }
        await swiftLint.setRuleDetailCommandHandler { Data("Loaded \($0) (\($0)): Its description\n".utf8) }
        let cache = MockCacheManager()
        cache.cachedRules = cached
        return (RuleRegistry(swiftLintCLI: swiftLint, cacheManager: cache), cache)
    }

    private func expectConfigured(_ rules: [Rule], sourceLocation: SourceLocation = #_sourceLocation) {
        let states = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0.isEnabled) })
        #expect(states[Self.optedIn] == true, sourceLocation: sourceLocation)
        #expect(states[Self.disabled] == false, sourceLocation: sourceLocation)
    }

    @Test("a rule opened before its details have loaded keeps its state")
    func openedRule() async {
        let (registry, _) = await makeRegistry()
        registry.setRulesForTesting(rules)
        registry.syncEnabledStates(with: config)

        for rule in rules { await registry.fetchRuleDetailsIfNeeded(id: rule.id) }

        #expect(registry.rules.map(\.description) == ["Its description", "Its description"])
        expectConfigured(registry.rules)
    }

    /// Loading in the background doesn't start in an Xcode test run, so this takes its last step by itself.
    @Test("a rule whose details load in the background keeps its state")
    func ruleLoadedInBackground() async {
        let (registry, _) = await makeRegistry()
        registry.setRulesForTesting(rules)
        registry.syncEnabledStates(with: config)

        for (index, rule) in rules.enumerated() {
            let detailed = await RuleRegistry.fetchDetailedRule(
                ruleId: rule.id,
                category: rule.category,
                isOptIn: rule.isOptIn,
                swiftLintCLI: registry.swiftLintCLI
            )
            registry.updateRule(at: index, with: detailed)
        }

        #expect(registry.rules.map(\.description) == ["Its description", "Its description"])
        expectConfigured(registry.rules)
    }

    @Test("rules loaded after the configuration was read are as it has them", arguments: [0, 30])
    func rulesLoadedLater(fillers: Int) async throws {
        let (registry, cache) = await makeRegistry(listing: table(fillers: fillers))
        registry.syncEnabledStates(with: config)

        let loaded = try await registry.loadRules()
        expectConfigured(loaded)
        expectConfigured(registry.rules)

        await registry.backgroundLoadingTask?.value
        #expect(registry.rules.count == fillers + 2)
        expectConfigured(registry.rules)
        // The cache is every workspace's, so it keeps the defaults.
        #expect(cache.cachedRules.allSatisfy { $0.isEnabled == !$0.isOptIn })
    }

    @Test("cached rules are as the configuration has them when SwiftLint fails")
    func cachedRules() async throws {
        let (registry, _) = await makeRegistry(cached: rules, failing: true)
        registry.syncEnabledStates(with: config)

        expectConfigured(try await registry.loadRules())
        expectConfigured(registry.rules)
    }

    @Test("rules go by the last configuration read")
    func anotherConfiguration() async throws {
        let (registry, _) = await makeRegistry(listing: table(fillers: 0))
        registry.syncEnabledStates(with: config)
        registry.syncEnabledStates(with: YAMLConfigurationEngine.YAMLConfig())

        let loaded = try await registry.loadRules()
        #expect(loaded.allSatisfy { $0.isEnabled == !$0.isOptIn })
    }

    @Test("a rule whose details can't be loaded has its default state", arguments: [true, false])
    func failedDetails(isOptIn: Bool) async {
        let rule = await RuleRegistry.fetchDetailedRule(
            ruleId: "failing_rule",
            category: .style,
            isOptIn: isOptIn,
            swiftLintCLI: MockSwiftLintCLIActor(shouldFail: true)
        )
        #expect(rule.isEnabled == !isOptIn)
    }
}
