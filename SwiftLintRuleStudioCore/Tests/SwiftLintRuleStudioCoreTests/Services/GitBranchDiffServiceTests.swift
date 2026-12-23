//
//  GitBranchDiffServiceTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for GitBranchDiffService
//

import Foundation
import LintStudioCore
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct GitBranchDiffServiceTests {

    // MARK: - Helpers

    private func createTempGitRepo(initialConfig: String) throws -> URL {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitBranchDiffTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let git = "/usr/bin/git"
        try shellExec(git, args: ["init"], at: tempDir)
        try shellExec(git, args: ["config", "user.email", "test@test.com"], at: tempDir)
        try shellExec(git, args: ["config", "user.name", "Test"], at: tempDir)

        let configPath = tempDir.appendingPathComponent(".swiftlint.yml")
        try initialConfig.write(to: configPath, atomically: true, encoding: .utf8)
        try shellExec(git, args: ["add", "."], at: tempDir)
        try shellExec(git, args: ["commit", "-m", "Initial commit"], at: tempDir)

        return tempDir
    }

    private func createBranch(at repoDir: URL, name: String, config: String) throws {
        let git = "/usr/bin/git"
        try shellExec(git, args: ["checkout", "-b", name], at: repoDir)
        let configPath = repoDir.appendingPathComponent(".swiftlint.yml")
        try config.write(to: configPath, atomically: true, encoding: .utf8)
        try shellExec(git, args: ["add", "."], at: repoDir)
        try shellExec(git, args: ["commit", "-m", "Config on \(name)"], at: repoDir)
        try shellExec(git, args: ["checkout", "-"], at: repoDir)
    }

    private func cleanup(_ dir: URL) {
        try? FileManager.default.removeItem(at: dir)
    }

    @discardableResult
    private func shellExec(_ executable: String, args: [String], at directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = args
        process.currentDirectoryURL = directory
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Tests

    @Test("Lists available refs in repo")
    func testListRefs() async throws {
        let repoDir = try createTempGitRepo(
            initialConfig: "disabled_rules:\n  - trailing_whitespace\n"
        )
        defer { cleanup(repoDir) }
        try createBranch(at: repoDir, name: "feature-a", config: "disabled_rules:\n  - line_length\n")

        let service = GitBranchDiffService(gitService: GitServiceActor())
        let refs = try await service.listAvailableRefs(at: repoDir)

        let current = try #require(refs.currentBranch)
        #expect(refs.branches.sorted() == [current, "feature-a"].sorted())
        #expect(refs.otherBranches == ["feature-a"])
    }

    @Test("With a commit checked out, only the branches are listed, and none is current")
    func testListRefsWithoutABranch() async throws {
        let repoDir = try createTempGitRepo(initialConfig: "line_length: 120\n")
        defer { cleanup(repoDir) }
        try createBranch(at: repoDir, name: "feature-a", config: "line_length: 140\n")
        try shellExec("/usr/bin/git", args: ["checkout", "--detach"], at: repoDir)

        let refs = try await GitBranchDiffService(gitService: GitServiceActor()).listAvailableRefs(at: repoDir)

        #expect(refs.currentBranch == nil)
        #expect(refs.branches.count == 2)
        #expect(refs.otherBranches == refs.branches)
        #expect(refs.otherBranches.contains("feature-a"))
    }

    @Test("Compares config between branches")
    func testCompareConfigBetweenBranches() async throws {
        let mainConfig = "opt_in_rules:\n  - empty_count\n"
        let branchConfig = "opt_in_rules:\n  - array_init\n"

        let repoDir = try createTempGitRepo(initialConfig: mainConfig)
        defer { cleanup(repoDir) }
        try createBranch(at: repoDir, name: "other-branch", config: branchConfig)

        let service = GitBranchDiffService(
            gitService: GitServiceActor(),
            comparisonService: ConfigComparisonService()
        )
        let result = try await service.compareConfigWithBranch(
            repoPath: repoDir,
            branch: "other-branch",
            configRelativePath: ".swiftlint.yml"
        )

        #expect(result.totalDifferences > 0)
        #expect(result.onlyInFirst.contains("empty_count"))
        #expect(result.onlyInSecond.contains("array_init"))
    }

    /// The branch's file is compared from a copy in a temporary folder, where `team.yml` isn't.
    @Test("A rule the parent config turns off, and only the branch turns on, differs")
    func testBranchOverridesParentConfig() async throws {
        let own = "parent_config: team.yml\n"
        let repoDir = try createTempGitRepo(initialConfig: own)
        defer { cleanup(repoDir) }
        try createBranch(at: repoDir, name: "naming", config: own + "opt_in_rules: [identifier_name]\n")
        try "disabled_rules: [identifier_name]\n".write(
            to: repoDir.appendingPathComponent("team.yml"),
            atomically: true,
            encoding: .utf8
        )

        let result = try await GitBranchDiffService(gitService: GitServiceActor()).compareConfigWithBranch(
            repoPath: repoDir,
            branch: "naming",
            configRelativePath: ".swiftlint.yml",
            knownRules: [
                Rule(id: "identifier_name", name: "", description: "", category: .style, isOptIn: false),
            ]
        )

        #expect(result.onlyInFirst.isEmpty)
        #expect(result.onlyInSecond == ["identifier_name"])
    }

    @Test("Identical configs on different branches show no differences")
    func testIdenticalBranchConfigs() async throws {
        let config = "rules:\n  force_cast: true\n"
        let repoDir = try createTempGitRepo(initialConfig: config)
        defer { cleanup(repoDir) }
        try createBranch(at: repoDir, name: "same-config", config: config)

        let service = GitBranchDiffService(
            gitService: GitServiceActor(),
            comparisonService: ConfigComparisonService()
        )
        let result = try await service.compareConfigWithBranch(
            repoPath: repoDir,
            branch: "same-config",
            configRelativePath: ".swiftlint.yml"
        )

        #expect(result.totalDifferences == 0)
    }

    @Test("Non-git repo throws error")
    func testNonGitRepoThrows() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitBranchDiffTests-nonrepo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { cleanup(tempDir) }

        let service = GitBranchDiffService(gitService: GitServiceActor())
        await #expect(throws: GitBranchDiffError.self) {
            _ = try await service.listAvailableRefs(at: tempDir)
        }
    }
}
