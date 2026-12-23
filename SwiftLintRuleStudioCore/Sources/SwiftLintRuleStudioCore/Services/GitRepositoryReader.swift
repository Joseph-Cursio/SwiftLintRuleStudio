//
//  GitRepositoryReader.swift
//  SwiftLintRuleStudio
//
//  What a git repository has on its branches, read without checking anything out
//

import Foundation
import LintStudioCore

/// Reads branches with git, where LintStudioUI's `GitServiceActor` doesn't say enough: it lists a detached HEAD
/// among the branches.
actor GitRepositoryReader {
    private let git = CLIToolActor(
        toolName: "git",
        searchPaths: ["/usr/bin/git"],
        timeoutSeconds: 30,
        successExitCodes: [0]
    )

    /// The local branches of the repository `folder` is in, in the order the user's settings give. `git branch` has a
    /// line for a detached HEAD too, `(HEAD detached at 1.0)` in the user's language, which is left out.
    func branches(at folder: URL) async throws -> [String] {
        try await run(["branch", "--list", "--no-column", "--format=%(refname) %(refname:short)"], in: folder)
            .split(separator: "\n")
            .filter { $0.hasPrefix("refs/heads/") }
            .compactMap { $0.split(separator: " ").last.map(String.init) }
    }

    private func run(_ arguments: [String], in folder: URL) async throws -> String {
        try await git.run(arguments: ["-C", folder.path] + arguments).stdoutString
    }
}
