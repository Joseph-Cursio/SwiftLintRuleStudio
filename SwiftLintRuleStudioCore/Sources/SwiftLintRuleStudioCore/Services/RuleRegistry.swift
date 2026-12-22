//
//  RuleRegistry.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation
import Observation
import SwiftLintCLISeam

/// Service for managing SwiftLint rules metadata
@MainActor
public protocol RuleRegistryProtocol {
    /// Load all SwiftLint rules from the CLI or cache
    func loadRules() async throws -> [Rule]
    /// Get a specific rule by its identifier
    func getRule(id: String) -> Rule?
    /// Refresh rules by re-fetching from the SwiftLint CLI
    func refreshRules() async throws
    /// The currently loaded rules
    var rules: [Rule] { get }
}

@MainActor
@Observable
public class RuleRegistry: RuleRegistryProtocol {
    public private(set) var rules: [Rule] = []
    public private(set) var isLoading: Bool = false
    public private(set) var error: Error?

    public let swiftLintCLI: SwiftLintCLIProtocol
    public let cacheManager: CacheManagerProtocol
    // Not observed: a task handle shouldn't trigger view updates. Keeping it a plain
    // stored property also lets `nonisolated(unsafe)` take effect so `deinit` can cancel it.
    @ObservationIgnored nonisolated(unsafe) var backgroundLoadingTask: Task<Void, Never>?

    /// What the workspace's configuration turns on, once ``syncEnabledStates(with:)`` has been told. SwiftLint
    /// and the cache know only a rule's default, so every rule taken in goes by this.
    @ObservationIgnored private var enablement: RuleEnablement?

    public init(swiftLintCLI: SwiftLintCLIProtocol, cacheManager: CacheManagerProtocol) {
        self.swiftLintCLI = swiftLintCLI
        self.cacheManager = cacheManager
    }

    deinit {
        backgroundLoadingTask?.cancel()
    }

    nonisolated public static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    public func loadRules() async throws -> [Rule] {
        // Cancel any existing background loading
        backgroundLoadingTask?.cancel()
        backgroundLoadingTask = nil

        isLoading = true
        defer { isLoading = false }

        do {
            // Try to load from cache first
            if let cachedRules = try? cacheManager.loadCachedRules() {
                updateRules(cachedRules)
            }

            // Always try to refresh from SwiftLint
            let freshRules = try await fetchRulesFromSwiftLint()
            updateRules(freshRules)
            try? cacheManager.saveCachedRules(freshRules)
            return rules
        } catch {
            self.error = error
            // Return cached rules if available, even if refresh failed
            if rules.isEmpty {
                throw error
            }
            return rules
        }
    }

    public func getRule(id: String) -> Rule? {
        rules.first { $0.id == id }
    }

    /// Shows `updatedRules`, each turned on or off as the configuration has it.
    public func updateRules(_ updatedRules: [Rule]) {
        guard let enablement else {
            rules = updatedRules
            return
        }
        rules = updatedRules.map { rule in
            var configured = rule
            configured.isEnabled = enablement.isEnabled(rule)
            return configured
        }
    }

    /// Fetch details for a specific rule on demand (useful when rule was loaded without details)
    public func fetchRuleDetailsIfNeeded(id: String) async {
        guard let rule = getRule(id: id),
              rule.markdownDocumentation == nil || rule.markdownDocumentation?.isEmpty == true else {
            // Rule already has documentation
            return
        }

        guard let detailedRule = try? await fetchRuleDetails(
            identifier: rule.id,
            category: rule.category,
            isOptIn: rule.isOptIn,
            isAnalyzer: rule.isAnalyzer,
            usesSourceKit: rule.usesSourceKit
        ) else { return }

        // Update the rule in the rules array
        if let index = rules.firstIndex(where: { $0.id == id }) {
            var updatedRules = rules
            updatedRules[index] = detailedRule
            updateRules(updatedRules)
            // @Observable automatically notifies observers on mutation — no manual send needed
        }
    }

    public func refreshRules() async throws {
        _ = try await loadRules()
    }

    /// Update each rule's `isEnabled` to match the actual YAML configuration, and that of the rules still to come.
    public func syncEnabledStates(with config: YAMLConfigurationEngine.YAMLConfig) {
        enablement = RuleEnablement(config)
        updateRules(rules)
    }

#if DEBUG
    /// Test-only helper to inject rules without hitting SwiftLint CLI.
    public func setRulesForTesting(_ rules: [Rule]) {
        self.rules = rules
    }
#endif
}
