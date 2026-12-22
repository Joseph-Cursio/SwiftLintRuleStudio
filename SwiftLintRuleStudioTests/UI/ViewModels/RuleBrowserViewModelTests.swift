//
//  RuleBrowserViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for RuleBrowserViewModel filtering and sorting
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct RuleBrowserViewModelTests {

    private struct StubSwiftLintCLI: SwiftLintCLIProtocol {
        func detectSwiftLintPath() throws -> URL { throw SwiftLintError.notFound }
        func executeRulesCommand() throws -> Data { Data() }
        func executeRuleDetailCommand(ruleId _: String) throws -> Data { Data() }
        func generateDocsForRule(ruleId _: String) throws -> String { "" }
        func executeLintCommand(configPath _: URL?, workspacePath _: URL) throws -> Data { Data() }
        func getVersion() throws -> String { "0.0.0" }
    }

    private func makeRegistry(with rules: [Rule]) -> RuleRegistry {
        let cache = CacheManager.createForTesting()
        let registry = RuleRegistry(swiftLintCLI: StubSwiftLintCLI(), cacheManager: cache)
        registry.setRulesForTesting(rules)
        return registry
    }

    @MainActor
    private struct RuleSeed {
        let id: String
        let name: String
        let description: String
        let category: RuleCategory
        let isOptIn: Bool
        let isEnabled: Bool
    }

    private func makeRule(_ seed: RuleSeed) -> Rule {
        Rule(
            id: seed.id,
            name: seed.name,
            description: seed.description,
            category: seed.category,
            isOptIn: seed.isOptIn,
            severity: nil,
            parameters: nil,
            triggeringExamples: [],
            nonTriggeringExamples: [],
            documentation: nil,
            isEnabled: seed.isEnabled,
            supportsAutocorrection: false,
            minimumSwiftVersion: nil,
            defaultSeverity: nil,
            markdownDocumentation: nil
        )
    }

    @Test("RuleBrowserViewModel filters by search and status")
    func testSearchAndStatusFilters() {
        let rules = [
            makeRule(.init(
                id: "force_cast",
                name: "Force Cast",
                description: "Avoid force casts",
                category: .lint,
                isOptIn: false,
                isEnabled: true
            )),
            makeRule(.init(
                id: "trailing_whitespace",
                name: "Trailing Whitespace",
                description: "Remove whitespace",
                category: .style,
                isOptIn: false,
                isEnabled: false
            )),
            makeRule(.init(
                id: "opt_in_rule",
                name: "Opt In Rule",
                description: "Loading...",
                category: .performance,
                isOptIn: true,
                isEnabled: false
            )),
        ]

        let viewModel = RuleBrowserViewModel(ruleRegistry: makeRegistry(with: rules))

        viewModel.searchText = "force"
        #expect(viewModel.filteredRules.map(\.id) == ["force_cast"])

        viewModel.searchText = "loading"
        #expect(viewModel.filteredRules.isEmpty)

        viewModel.searchText = ""
        viewModel.selectedStatus = .enabled
        #expect(viewModel.filteredRules.map(\.id) == ["force_cast"])

        viewModel.selectedStatus = .disabled
        #expect(viewModel.filteredRules.map(\.id).sorted() == ["opt_in_rule", "trailing_whitespace"])

        viewModel.selectedStatus = .all
        viewModel.selectedType = .optIn
        #expect(viewModel.filteredRules.map(\.id) == ["opt_in_rule"])
    }

    @Test("RuleBrowserViewModel filters by category and sorts")
    func testCategoryAndSorting() {
        let rules = [
            makeRule(.init(
                id: "b_rule",
                name: "Beta",
                description: "B",
                category: .style,
                isOptIn: false,
                isEnabled: true
            )),
            makeRule(.init(
                id: "a_rule",
                name: "Alpha",
                description: "A",
                category: .lint,
                isOptIn: false,
                isEnabled: true
            )),
            makeRule(.init(
                id: "c_rule",
                name: "Gamma",
                description: "C",
                category: .style,
                isOptIn: false,
                isEnabled: true
            )),
        ]

        let viewModel = RuleBrowserViewModel(ruleRegistry: makeRegistry(with: rules))

        viewModel.selectedCategory = .style
        #expect(viewModel.filteredRules.map(\.id).sorted() == ["b_rule", "c_rule"])

        viewModel.selectedCategory = nil
        viewModel.selectedSortOption = .identifier
        #expect(viewModel.filteredRules.map(\.id) == ["a_rule", "b_rule", "c_rule"])
    }

    @Test("RuleBrowserViewModel categoryCounts respect filters")
    func testCategoryCounts() {
        let rules = [
            makeRule(.init(
                id: "a_rule",
                name: "Alpha Rule",
                description: "Alpha",
                category: .lint,
                isOptIn: false,
                isEnabled: true
            )),
            makeRule(.init(
                id: "b_rule",
                name: "Beta Rule",
                description: "Beta",
                category: .style,
                isOptIn: false,
                isEnabled: false
            )),
            makeRule(.init(
                id: "c_rule",
                name: "Gamma Rule",
                description: "Gamma",
                category: .performance,
                isOptIn: true,
                isEnabled: true
            )),
        ]

        let viewModel = RuleBrowserViewModel(ruleRegistry: makeRegistry(with: rules))

        viewModel.searchText = "rule"
        viewModel.selectedStatus = .enabled

        let counts = viewModel.categoryCounts
        #expect(counts[.lint] == 1)
        #expect(counts[.performance] == 1)
        #expect(counts[.style] == nil)
    }

    @Test("RuleBrowserViewModel clearFilters resets state")
    func testClearFilters() {
        let rules = [
            makeRule(.init(
                id: "rule",
                name: "Rule",
                description: "Rule",
                category: .lint,
                isOptIn: false,
                isEnabled: true
            )),
        ]
        let viewModel = RuleBrowserViewModel(ruleRegistry: makeRegistry(with: rules))

        viewModel.searchText = "rule"
        viewModel.selectedCategory = .lint
        viewModel.selectedStatus = .enabled

        viewModel.clearFilters()
        #expect(viewModel.searchText.isEmpty)
        #expect(viewModel.selectedCategory == nil)
        #expect(viewModel.selectedStatus == .all)
    }

    @Test(
        "a rule whose name arrives and changes its place gets another row, and the others keep theirs",
        .timeLimit(.minutes(1))
    )
    func testNameArrivingReplacesOnlyTheRow() async {
        func rule(_ id: String, named name: String) -> Rule {
            makeRule(.init(id: id, name: name, description: "", category: .style, isOptIn: false, isEnabled: true))
        }
        let registry = makeRegistry(with: [rule("a", named: "A"), rule("b", named: "B"), rule("c", named: "C")])
        let viewModel = RuleBrowserViewModel(ruleRegistry: registry)
        let before = viewModel.listRows.rows

        registry.setRulesForTesting([rule("a", named: "Z"), rule("b", named: "B"), rule("c", named: "C")])
        while viewModel.filteredRules.first?.id == "a" { await Task.yield() }

        let after = viewModel.listRows.rows
        #expect(after.map(\.element) == viewModel.filteredRules)
        #expect(after.map(\.element.id) == ["b", "c", "a"])
        #expect(after.prefix(2).map(\.id) == before.dropFirst().map(\.id))
        #expect(after.last?.id != before.first?.id)
    }
}
