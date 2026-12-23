import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// Branch Diff: the branches and tags it offers, and what it says about the file on one of them.
extension RuleStudioWorld {
    /// `Given the project is a git repository, …`, or a folder in one.
    func makeRepository(aroundProject: Bool, branch: String) async throws {
        guard repository == nil else {
            throw StepFailure("The project is in a git repository already.")
        }
        repository = try await ScenarioRepository(
            in: aroundProject ? files.project.deletingLastPathComponent() : files.project,
            projectPath: aroundProject ? files.project.lastPathComponent + "/" : "",
            branch: branch
        )
    }

    /// `Given the branch … has this …:`, and the same for a tag.
    func commit(_ entry: ScenarioRepository.Entry, to path: String, on reference: String) async throws {
        try requireRepository()
        try await repository?.write(entry, to: path, on: reference)
    }

    /// `Given the tag … is checked out`.
    func checkOut(tag: String) async throws {
        try requireRepository()
        try await repository?.checkOut(tag: tag)
    }

    /// What Branch Diff reads when the user opens it.
    func gitReferences() async throws -> GitRefs {
        try await GitBranchDiffService().listAvailableRefs(at: files.project)
    }

    /// The menu under **Compare with**, as `GitBranchDiffView` fills it: every branch but the current one, unless git
    /// lists only one, then the tags.
    func offeredReferences() async throws -> [(section: String, name: String)] {
        let references = try await gitReferences()
        let others = references.branches.count > 1
            ? references.branches.filter { $0 != references.currentBranch }
            : []
        return others.map { ("Branches", $0) } + references.tags.map { ("Tags", $0) }
    }

    /// What Branch Diff says once the user has chosen `name` and clicked **Compare**.
    func branchDiff(with name: String) async throws -> ConfigComparisonResult {
        try requireNothingRefused()
        let rules = try requireKnownRules()
        let offered = try await offeredReferences().map(\.name)
        guard offered.contains(name) else {
            throw StepFailure("Branch Diff doesn't offer \(name), only \(offered.joined(separator: ", ")).")
        }
        return try await GitBranchDiffService().compareConfigWithBranch(
            repoPath: files.project,
            branch: name,
            configRelativePath: ".swiftlint.yml",
            knownRules: rules
        )
    }

    private func requireRepository() throws {
        guard repository != nil else {
            throw StepFailure(
                "No git repository yet: the scenario needs "
                    + "\"Given the project is a git repository, on the branch main\"."
            )
        }
    }
}
