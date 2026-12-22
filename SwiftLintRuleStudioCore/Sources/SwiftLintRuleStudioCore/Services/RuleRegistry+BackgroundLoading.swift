import Foundation
import SwiftLintCLISeam

extension RuleRegistry {
    /// Start background loading for remaining rules
    public func startBackgroundLoading(for rules: [Rule], startingIndex: Int) {
        if Self.isRunningTests {
            return
        }
        // Cancel any existing background loading task
        backgroundLoadingTask?.cancel()

        let rulesData = buildRulesData(from: rules, startingIndex: startingIndex)
        // Build the update callback outside the Task so its `[weak self]` captures the
        // method's immutable `self`. Capturing `weak self` on the Task and again on a
        // nested @Sendable closure would read a mutable captured var across isolation,
        // which Swift 6 rejects.
        let update: @Sendable (Int, Rule) async -> Void = { [weak self] index, rule in
            await self?.updateRule(at: index, with: rule)
        }
        backgroundLoadingTask = Task { [swiftLintCLI] in
            await Self.runBackgroundBatches(
                rulesData: rulesData,
                swiftLintCLI: swiftLintCLI,
                update: update
            )
        }
    }

    func updateRule(at index: Int, with rule: Rule) {
        guard index < rules.count else { return }
        var updatedRules = rules
        updatedRules[index] = rule
        updateRules(updatedRules)
    }

    func buildRulesData(
        from rules: [Rule],
        startingIndex: Int
    ) -> [RuleBackgroundData] {
        var currentIndex = startingIndex
        return rules.map { rule in
            defer { currentIndex += 1 }
            return RuleBackgroundData(
                id: rule.id,
                category: rule.category,
                isOptIn: rule.isOptIn,
                isAnalyzer: rule.isAnalyzer,
                usesSourceKit: rule.usesSourceKit,
                index: currentIndex
            )
        }
    }
}

extension RuleRegistry {
    struct RuleBackgroundData {
        let id: String
        let category: RuleCategory
        let isOptIn: Bool
        let isAnalyzer: Bool
        let usesSourceKit: Bool
        let index: Int
    }

    static func runBackgroundBatches(
        rulesData: [RuleBackgroundData],
        swiftLintCLI: SwiftLintCLIProtocol,
        update: @Sendable @escaping (Int, Rule) async -> Void
    ) async {
        let batchSize = 10
        for batchStart in stride(from: 0, to: rulesData.count, by: batchSize) {
            if Task.isCancelled {
                break
            }

            let batchEnd = min(batchStart + batchSize, rulesData.count)
            let batch = Array(rulesData[batchStart..<batchEnd])
            await loadBatch(
                batch,
                swiftLintCLI: swiftLintCLI,
                update: update
            )
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    static func loadBatch(
        _ batch: [RuleBackgroundData],
        swiftLintCLI: SwiftLintCLIProtocol,
        update: @Sendable @escaping (Int, Rule) async -> Void
    ) async {
        await withTaskGroup(of: (Int, Rule).self) { group in
            for data in batch {
                group.addTask { @Sendable in
                    let rule = await fetchDetailedRule(
                        ruleId: data.id,
                        category: data.category,
                        isOptIn: data.isOptIn,
                        swiftLintCLI: swiftLintCLI,
                        isAnalyzer: data.isAnalyzer,
                        usesSourceKit: data.usesSourceKit
                    )
                    return (data.index, rule)
                }
            }

            for await (index, detailedRule) in group {
                await update(index, detailedRule)
            }
        }
    }

    static func fetchDetailedRule(
        ruleId: String,
        category: RuleCategory,
        isOptIn: Bool,
        swiftLintCLI: SwiftLintCLIProtocol,
        isAnalyzer: Bool = false,
        usesSourceKit: Bool = false
    ) async -> Rule {
        do {
            return try await withTimeout(
                seconds: 30,
                ruleId: ruleId
            ) {
                try await fetchRuleDetailsHelper(
                    identifier: ruleId,
                    category: category,
                    isOptIn: isOptIn,
                    swiftLintCLI: swiftLintCLI,
                    isAnalyzer: isAnalyzer,
                    usesSourceKit: usesSourceKit
                )
            }
        } catch {
            return Rule(
                id: ruleId,
                name: ruleId,
                description: "No description available",
                category: category,
                isOptIn: isOptIn,
                isAnalyzer: isAnalyzer,
                usesSourceKit: usesSourceKit,
                parameters: nil,
                triggeringExamples: [],
                nonTriggeringExamples: [],
                documentation: nil,
                isEnabled: !isOptIn
            )
        }
    }

    static func withTimeout<T: Sendable>(
        seconds: UInt64,
        ruleId: String,
        operation: @Sendable @escaping () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(nanoseconds: seconds * 1_000_000_000)
                let message = "Rule detail fetch timed out for \(ruleId)"
                throw NSError(
                    domain: "RuleRegistry",
                    code: 3,
                    userInfo: [NSLocalizedDescriptionKey: message]
                )
            }

            guard let result = try await group.next() else {
                let message = "Rule detail fetch cancelled for \(ruleId)"
                throw NSError(
                    domain: "RuleRegistry",
                    code: 4,
                    userInfo: [NSLocalizedDescriptionKey: message]
                )
            }
            group.cancelAll()
            return result
        }
    }
}
