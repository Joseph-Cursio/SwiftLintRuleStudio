import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The steps about Branch Diff.
extension RuleStudioSteps {
    static func defineBranches(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the project is a git repository, on the branch {word}") { @MainActor world, context in
            try await world.makeRepository(aroundProject: false, branch: context.arguments[0].text)
        }
        try registry.define(
            "the project is a folder in a git repository, on the branch {word}"
        ) { @MainActor world, context in
            try await world.makeRepository(aroundProject: true, branch: context.arguments[0].text)
        }
        try registry.define("the branch {word} has this {word}:") { @MainActor world, context in
            try await commit(context, to: "refs/heads/", in: world)
        }
        try registry.define("the tag {word} has this {word}:") { @MainActor world, context in
            try await commit(context, to: "refs/tags/", in: world)
        }
        try registry.define("the branch {word} has {word} as a link to {word}") { @MainActor world, context in
            try await world.commit(
                .link(to: context.arguments[2].text),
                to: context.arguments[1].text,
                on: "refs/heads/" + context.arguments[0].text
            )
        }
        try registry.define("the tag {word} is checked out") { @MainActor world, context in
            try await world.checkOut(tag: context.arguments[0].text)
        }
        try defineBranchChecks(in: &registry)
    }

    private static func defineBranchChecks(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Branch Diff offers:") { @MainActor world, context in
            try await checkRows(
                world.offeredReferences().map { [$0.section, $0.name] },
                against: context.dataTable(),
                columns: ["section", "name"],
                what: "What Branch Diff offers"
            )
        }
        try registry.define("Branch Diff shows {word} as the current branch") { @MainActor world, context in
            let current = try await world.gitReferences().currentBranch
            try expectEqual(current ?? "none", context.arguments[0].text, what: "The current branch")
        }
        try registry.define("Branch Diff says no branch is checked out") { @MainActor world, _ in
            if let current = try await world.gitReferences().currentBranch {
                throw StepFailure("Branch Diff shows the current branch, \(current).")
            }
        }
        try registry.define("Branch Diff says the project is not in a git repository") { @MainActor world, _ in
            do {
                let current = try await world.gitReferences().currentBranch
                throw StepFailure("Branch Diff shows the current branch, \(current ?? "none").")
            } catch GitBranchDiffError.notGitRepo {
                // As the step says.
            }
        }
        try registry.define("Branch Diff with {word} shows:") { @MainActor world, context in
            let name = context.arguments[0].text
            try await checkRows(
                rows(of: world.branchDiff(with: name), name: name),
                against: context.dataTable(),
                columns: ["section", "rule", "line"],
                what: "Branch Diff"
            )
        }
        try registry.define("Branch Diff with {word} shows no differences") { @MainActor world, context in
            let name = context.arguments[0].text
            try await expectNoRows(rows(of: world.branchDiff(with: name), name: name), what: "Branch Diff")
        }
        try registry.define("Branch Diff can't compare with {word}: {string}") { @MainActor world, context in
            let result: ConfigComparisonResult
            do {
                result = try await world.branchDiff(with: context.arguments[0].text)
            } catch let failure as StepFailure {
                throw failure
            } catch {
                return try expectEqual(error.localizedDescription, context.arguments[1].text, what: "The app's message")
            }
            throw StepFailure("Branch Diff compares the two, and finds \(result.totalDifferences) differences.")
        }
    }

    private static func commit(
        _ context: StepContext,
        to namespace: String,
        in world: RuleStudioWorld
    ) async throws {
        try await world.commit(
            .file(context.docString().content + "\n"),
            to: context.arguments[1].text,
            on: namespace + context.arguments[0].text
        )
    }

    /// The entries, in the order and under the titles `GitBranchDiffView` gives them.
    private static func rows(of result: ConfigComparisonResult, name: String) -> [[String]] {
        result.onlyInFirst.map { ["Runs Only on the Current Branch", $0, ""] }
            + result.onlyInSecond.map { ["Runs Only on \(name)", $0, ""] }
            + result.inBothDifferent.flatMap { diff in
                diff.differences.map { ["Different Settings", diff.ruleId, $0] }
            }
            + result.pathDifferences.map { ["Paths", "", $0] }
            + result.otherDifferences.map { ["Other Settings (Current → \(name))", "", $0] }
    }
}
