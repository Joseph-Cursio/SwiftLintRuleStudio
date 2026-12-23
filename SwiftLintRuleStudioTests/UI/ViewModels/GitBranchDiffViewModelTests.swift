//
//  GitBranchDiffViewModelTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for GitBranchDiffViewModel state management and service delegation
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

private final class SpyGitBranchDiffService: GitBranchDiffServiceProtocol, @unchecked Sendable {
    private let refsToReturn: GitRefs?
    private let comparisonResultToReturn: ConfigComparisonResult?
    private let errorToThrow: Error?
    private let compareErrorToThrow: Error?

    var listRefsCallCount = 0
    var compareCallCount = 0
    var lastComparedBranch: String?
    var lastCompareConfigPath: String?

    init(
        refsToReturn: GitRefs? = nil,
        comparisonResultToReturn: ConfigComparisonResult? = nil,
        errorToThrow: Error? = nil,
        compareErrorToThrow: Error? = nil
    ) {
        self.refsToReturn = refsToReturn
        self.comparisonResultToReturn = comparisonResultToReturn
        self.errorToThrow = errorToThrow
        self.compareErrorToThrow = compareErrorToThrow
    }

    func listAvailableRefs(at _: URL) throws -> GitRefs {
        listRefsCallCount += 1
        if let error = errorToThrow {
            throw error
        }
        return refsToReturn ?? GitRefs(currentBranch: "main", branches: ["main"], tags: [])
    }

    func compareConfigWithBranch(
        repoPath _: URL,
        branch: String,
        configRelativePath: String
    ) throws -> ConfigComparisonResult {
        compareCallCount += 1
        lastComparedBranch = branch
        lastCompareConfigPath = configRelativePath
        if let error = compareErrorToThrow {
            throw error
        }
        return comparisonResultToReturn ?? ConfigComparisonResult(
            onlyInFirst: [], onlyInSecond: [], inBothDifferent: [], inBothSame: [],
            diff: YAMLConfigurationEngine.ConfigDiff(
                addedRules: [], removedRules: [], modifiedRules: [], before: "", after: ""
            )
        )
    }
}

/// A service whose first `listAvailableRefs` parks on a gate and returns `refs[0]`;
/// later calls return the corresponding later element immediately.
private final class GatedGitBranchDiffService: GitBranchDiffServiceProtocol, @unchecked Sendable {
    private let gate: SupersededTaskGate
    private let refs: [GitRefs]

    init(gate: SupersededTaskGate, refs: [GitRefs]) {
        self.gate = gate
        self.refs = refs
    }

    func listAvailableRefs(at _: URL) async throws -> GitRefs {
        let index = await gate.arrive()
        return refs[min(index, refs.count - 1)]
    }

    func compareConfigWithBranch(
        repoPath _: URL, branch _: String, configRelativePath _: String
    ) throws -> ConfigComparisonResult {
        ConfigComparisonResult(
            onlyInFirst: [], onlyInSecond: [], inBothDifferent: [], inBothSame: [],
            diff: YAMLConfigurationEngine.ConfigDiff(
                addedRules: [], removedRules: [], modifiedRules: [], before: "", after: ""
            )
        )
    }
}

/// Holds the first comparison back until its gate opens.
private struct GatedCompareService: GitBranchDiffServiceProtocol {
    let gate: SupersededTaskGate
    let result: ConfigComparisonResult

    func listAvailableRefs(at _: URL) throws -> GitRefs {
        GitRefs(currentBranch: "main", branches: ["main"], tags: [])
    }

    func compareConfigWithBranch(
        repoPath _: URL, branch _: String, configRelativePath _: String
    ) async throws -> ConfigComparisonResult {
        await gate.arrive()
        return result
    }
}

@MainActor
struct GitBranchDiffViewModelTests {

    // MARK: - Helpers

    private static let workspacePath = URL(fileURLWithPath: "/project/MyApp")

    private func makeRefs(
        currentBranch: String = "main",
        branches: [String] = ["main", "develop"],
        tags: [String] = ["v1.0"]
    ) -> GitRefs {
        GitRefs(currentBranch: currentBranch, branches: branches, tags: tags)
    }

    private func makeComparisonResult() -> ConfigComparisonResult {
        ConfigComparisonResult(
            onlyInFirst: [], onlyInSecond: ["new_rule"],
            inBothDifferent: [], inBothSame: [],
            diff: YAMLConfigurationEngine.ConfigDiff(
                addedRules: ["new_rule"], removedRules: [], modifiedRules: [], before: "", after: ""
            )
        )
    }

    // MARK: - Initial State

    @Test("Initial state has nil refs, no selection, not loading, not flagged as non-git-repo")
    func testInitialState() {
        let service = SpyGitBranchDiffService()
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        #expect(viewModel.availableRefs == nil)
        #expect(viewModel.selectedRef == nil)
        #expect(viewModel.comparisonResult == nil)
        #expect(viewModel.isLoading == false)
        #expect(viewModel.isNotGitRepo == false)
        #expect(viewModel.error == nil)
    }

    // MARK: - loadRefs()

    @Test("loadRefs with nil workspacePath sets isNotGitRepo synchronously without calling service")
    func testLoadRefsWithNilWorkspacePathSetsIsNotGitRepo() {
        let service = SpyGitBranchDiffService()
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: nil)

        viewModel.loadRefs()

        #expect(viewModel.isNotGitRepo)
        #expect(service.listRefsCallCount == 0)
    }

    @Test("loadRefs populates availableRefs on success")
    func testLoadRefsPopulatesAvailableRefs() async throws {
        let refs = makeRefs()
        let service = SpyGitBranchDiffService(refsToReturn: refs)
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        viewModel.loadRefs()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(service.listRefsCallCount == 1)
        #expect(viewModel.availableRefs?.currentBranch == "main")
        #expect(viewModel.availableRefs?.branches == ["main", "develop"])
        #expect(viewModel.isLoading == false)
        #expect(viewModel.isNotGitRepo == false)
    }

    @Test("loadRefs with GitBranchDiffError sets isNotGitRepo (not error property)")
    func testLoadRefsGitBranchDiffErrorSetsIsNotGitRepo() async throws {
        let service = SpyGitBranchDiffService(errorToThrow: GitBranchDiffError.notGitRepo)
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        viewModel.loadRefs()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.isNotGitRepo)
        #expect(viewModel.error == nil)
        #expect(viewModel.isLoading == false)
    }

    @Test("loadRefs with configNotFoundOnBranch error also sets isNotGitRepo")
    func testLoadRefsConfigNotFoundSetsIsNotGitRepo() async throws {
        let service = SpyGitBranchDiffService(
            errorToThrow: GitBranchDiffError.configNotFoundOnBranch(branch: "feature")
        )
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        viewModel.loadRefs()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.isNotGitRepo)
        #expect(viewModel.error == nil)
    }

    @Test("loadRefs with non-GitBranchDiffError sets error property")
    func testLoadRefsNonGitErrorSetsError() async throws {
        let service = SpyGitBranchDiffService(
            errorToThrow: NSError(domain: "SpyError", code: 99, userInfo: nil)
        )
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        viewModel.loadRefs()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.error != nil)
        #expect(viewModel.isNotGitRepo == false)
    }

    @Test("loadRefs clears isLoading after task completes")
    func testLoadRefsClearsIsLoading() async throws {
        let service = SpyGitBranchDiffService(refsToReturn: makeRefs())
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        viewModel.loadRefs()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.isLoading == false)
    }

    @Test("A superseded loadRefs does not overwrite the newer run's result")
    func testSupersededLoadRefsDoesNotOverwrite() async throws {
        let gate = SupersededTaskGate()
        let staleRefs = makeRefs(currentBranch: "stale", branches: ["stale"], tags: [])
        let freshRefs = makeRefs(currentBranch: "fresh", branches: ["fresh"], tags: [])
        let service = GatedGitBranchDiffService(gate: gate, refs: [staleRefs, freshRefs])
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)

        viewModel.loadRefs()                    // run 1 parks in listAvailableRefs (would yield "stale")
        let staleTask = viewModel.loadRefsTask
        await gate.awaitFirstEntered()
        viewModel.loadRefs()                    // run 2 supersedes run 1 (yields "fresh")
        await viewModel.loadRefsTask?.value     // run 2 completes and applies its result
        await gate.release()                    // run 1 resumes — but was cancelled
        await staleTask?.value

        #expect(viewModel.availableRefs?.currentBranch == "fresh", "the superseded load must not overwrite refs")
        #expect(viewModel.isLoading == false)
    }

    // MARK: - compareWithSelected()

    @Test("compareWithSelected with nil selectedRef does not call service")
    func testCompareWithNilSelectedRefDoesNothing() {
        let service = SpyGitBranchDiffService()
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)
        viewModel.selectedRef = nil

        viewModel.compareWithSelected()

        #expect(service.compareCallCount == 0)
        #expect(viewModel.comparisonResult == nil)
    }

    @Test("compareWithSelected calls service with selectedRef and populates comparisonResult")
    func testCompareWithSelectedCallsService() async throws {
        let result = makeComparisonResult()
        let service = SpyGitBranchDiffService(refsToReturn: makeRefs(), comparisonResultToReturn: result)
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)
        viewModel.selectedRef = "develop"

        viewModel.compareWithSelected()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(service.compareCallCount == 1)
        #expect(service.lastComparedBranch == "develop")
        #expect(viewModel.comparisonResult?.onlyInSecond == ["new_rule"])
        #expect(viewModel.isLoading == false)
    }

    @Test("compareWithSelected passes correct configRelativePath to service")
    func testCompareWithSelectedPassesConfigRelativePath() async throws {
        let service = SpyGitBranchDiffService(comparisonResultToReturn: makeComparisonResult())
        let viewModel = GitBranchDiffViewModel(
            service: service,
            workspacePath: Self.workspacePath,
            configRelativePath: ".config/.swiftlint.yml"
        )
        viewModel.selectedRef = "main"

        viewModel.compareWithSelected()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(service.lastCompareConfigPath == ".config/.swiftlint.yml")
    }

    @Test("compareWithSelected on service error stores error property")
    func testCompareWithSelectedErrorSetsError() async throws {
        let service = SpyGitBranchDiffService(
            compareErrorToThrow: NSError(domain: "SpyError", code: 1, userInfo: nil)
        )
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)
        viewModel.selectedRef = "develop"

        viewModel.compareWithSelected()
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(viewModel.error != nil)
        #expect(viewModel.comparisonResult == nil)
        #expect(viewModel.isLoading == false)
    }

    // MARK: - Choosing another branch

    @Test("Choosing another branch takes the last comparison away", arguments: [false, true])
    func testAnotherBranchClearsTheComparison(fails: Bool) async {
        let service = SpyGitBranchDiffService(
            comparisonResultToReturn: makeComparisonResult(),
            compareErrorToThrow: fails ? NSError(domain: "SpyError", code: 1, userInfo: nil) : nil
        )
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)
        viewModel.selectedRef = "develop"
        viewModel.compareWithSelected()
        await viewModel.compareTask?.value
        #expect((viewModel.comparisonResult == nil) == fails)

        // Choosing the same one again changes nothing.
        viewModel.selectedRefString = "develop"
        #expect((viewModel.comparisonResult == nil) == fails)
        #expect((viewModel.error != nil) == fails)

        viewModel.selectedRefString = "main"
        #expect(viewModel.comparisonResult == nil)
        #expect(viewModel.error == nil)
    }

    @Test("A comparison still under way when another branch is chosen isn't shown")
    func testAnotherBranchCancelsTheComparison() async {
        let gate = SupersededTaskGate()
        let service = GatedCompareService(gate: gate, result: makeComparisonResult())
        let viewModel = GitBranchDiffViewModel(service: service, workspacePath: Self.workspacePath)
        viewModel.selectedRef = "develop"
        viewModel.compareWithSelected()
        let task = viewModel.compareTask
        await gate.awaitFirstEntered()

        viewModel.selectedRef = "main"
        #expect(viewModel.isLoading == false, "Compare is disabled while it loads")
        await gate.release()
        await task?.value

        #expect(viewModel.comparisonResult == nil)
        #expect(viewModel.isLoading == false)
    }
}
