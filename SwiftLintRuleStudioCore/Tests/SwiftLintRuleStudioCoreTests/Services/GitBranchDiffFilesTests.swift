//
//  GitBranchDiffFilesTests.swift
//  SwiftLintRuleStudioTests
//
//  Which files Branch Diff reads for a branch, in a real git repository
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct GitBranchDiffFilesTests {
    private typealias Case = BranchFilesCase

    /// Runs `git` in `folder` without the user's settings.
    private func git(_ arguments: String..., in folder: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder.path] + arguments
        process.environment = [
            "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null",
            "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
            "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.com",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "git \(arguments)")
    }

    private func write(_ files: [String: String], in folder: URL, around: URL) throws {
        for (path, text) in files {
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if text.hasPrefix("-> ") {
                try FileManager.default.createSymbolicLink(
                    atPath: file.path,
                    withDestinationPath: text.dropFirst(3).replacingOccurrences(of: Case.around, with: around.path)
                )
            } else {
                try text.write(to: file, atomically: true, encoding: .utf8)
            }
        }
    }

    /// Makes the case's repository, and gives the folder around it.
    private func makeRepository(_ testCase: BranchFilesCase) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitBranchDiffFilesTests-\(UUID().uuidString)", isDirectory: true)
        let repository = folder.appendingPathComponent("repo", isDirectory: true)
        try FileManager.default.createDirectory(at: repository, withIntermediateDirectories: true)
        try git("init", "-b", "main", in: repository)
        try git("commit", "--allow-empty", "-m", "Start", in: repository)
        for (branch, files) in [("release", testCase.release), ("main", testCase.main)] {
            if branch == "release" { try git("checkout", "-b", branch, in: repository) }
            try write(files, in: repository, around: folder)
            try git("add", "-A", in: repository)
            try git("commit", "--allow-empty", "-m", branch, in: repository)
            if branch == "release" { try git("checkout", "main", in: repository) }
        }
        try write(testCase.untracked, in: folder, around: folder)
        return folder
    }

    private func compare(_ project: URL) async throws -> ConfigComparisonResult {
        try await GitBranchDiffService().compareConfigWithBranch(
            repoPath: project,
            branch: "release",
            configRelativePath: ".swiftlint.yml"
        )
    }

    @Test("Each side is read with the files its branch has", arguments: BranchFilesCase.all)
    func testFilesRead(testCase: BranchFilesCase) async throws {
        let folder = try makeRepository(testCase)
        defer { try? FileManager.default.removeItem(at: folder) }

        let result = try await compare(folder.appendingPathComponent(testCase.project))

        #expect(result.onlyInSecond == testCase.offHere)
        #expect(result.onlyInFirst == testCase.offOnRelease)
        #expect(result.inBothDifferent.isEmpty)
        #expect(result.pathDifferences.isEmpty)
    }

    /// A disk that ignores letter case finds the file, before and after a checkout.
    @Test("A parent named in another letter case is the branch's too")
    func testLetterCase() async throws {
        let folder = try makeRepository(BranchFilesCase(
            testDescription: "",
            main: [".swiftlint.yml": "parent_config: Team.yml\n", "team.yml": Case.noTodo],
            release: [".swiftlint.yml": "parent_config: Team.yml\n", "team.yml": Case.noCast],
            offHere: [], offOnRelease: []
        ))
        defer { try? FileManager.default.removeItem(at: folder) }
        let isFound = FileManager.default.fileExists(atPath: folder.appendingPathComponent("repo/Team.yml").path)

        let result = try await compare(folder.appendingPathComponent("repo"))

        #expect(result.onlyInSecond == (isFound ? ["todo"] : []))
        #expect(result.onlyInFirst == (isFound ? ["force_cast"] : []))
    }

    @Test("A branch whose config is missing, or a link to nothing, has none", arguments: [
        nil, "-> nowhere.yml", "-> ../../nowhere.yml", "-> .swiftlint.yml",
        "-> \(Case.around)/nowhere.yml", "-> \(Case.around)/repo/nowhere.yml", "-> \(Case.around)/repo/.swiftlint.yml",
        "-> ../circle.yml",
    ])
    func testNoConfigOnTheBranch(config: String?) async throws {
        let release = config.map { [".swiftlint.yml": $0] } ?? [:]
        let folder = try makeRepository(BranchFilesCase(
            testDescription: "",
            main: [".swiftlint.yml": Case.noTodo],
            release: release,
            untracked: ["circle.yml": "-> repo/../circle.yml"],
            offHere: [], offOnRelease: []
        ))
        defer { try? FileManager.default.removeItem(at: folder) }

        let error = await #expect(throws: GitBranchDiffError.self) {
            try await compare(folder.appendingPathComponent("repo"))
        }
        #expect(error?.localizedDescription == "No .swiftlint.yml found on branch 'release'.")
    }

    /// A Mac's disk can't have such a name, so a checkout leaves that file out, and only that one.
    @Test("A file on the branch whose name isn't UTF-8 doesn't hide the others")
    func testNameThatIsNotUTF8() async throws {
        let folder = try makeRepository(BranchFilesCase(
            testDescription: "",
            main: [".swiftlint.yml": Case.noTodo],
            release: [".swiftlint.yml": "-> ../outside.yml"],
            untracked: ["outside.yml": Case.noCast],
            offHere: [], offOnRelease: []
        ))
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = folder.appendingPathComponent("repo")
        let script = """
            blob=$(printf text | git hash-object -w --stdin)
            tree=$( (git ls-tree release; printf '100644 blob %s\\tcaf\\351.txt\\n' "$blob") | git mktree)
            git update-ref refs/heads/release "$(git commit-tree -p release -m Name "$tree")"
            """
        try git("-c", "alias.add-name=!\(script)", "add-name", in: repository)

        let result = try await compare(repository)

        #expect(result.onlyInSecond == ["todo"])
        #expect(result.onlyInFirst == ["force_cast"])
    }

    @Test("The repository is only read")
    func testOnlyReads() async throws {
        let folder = try makeRepository(try #require(BranchFilesCase.all.first))
        defer { try? FileManager.default.removeItem(at: folder) }
        let before = try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted()

        _ = try await compare(folder.appendingPathComponent("repo"))

        #expect(try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted() == before)
    }
}
