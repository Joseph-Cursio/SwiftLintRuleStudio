//
//  GitBranchDiffViewTests.swift
//  SwiftLintRuleStudioTests
//
//  ViewInspector smoke test for GitBranchDiffView. Passing a nil
//  workspacePath drives the "Not a Git Repository" empty-state branch,
//  which doesn't need to talk to the service stub.
//

import AppKit
import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

private struct StubGitBranchDiffService: GitBranchDiffServiceProtocol {
    func listAvailableRefs(at _: URL) throws -> GitRefs {
        GitRefs(currentBranch: "main", branches: [], tags: [])
    }

    func compareConfigWithBranch(
        repoPath _: URL,
        branch _: String,
        configRelativePath _: String
    ) throws -> ConfigComparisonResult {
        ConfigComparisonResult(
            onlyInFirst: [], onlyInSecond: [], inBothDifferent: [], inBothSame: [],
            diff: YAMLConfigurationEngine.ConfigDiff(
                addedRules: [], removedRules: [], modifiedRules: [],
                before: "", after: ""
            )
        )
    }
}

/// Keeps the folders whose branches it was asked for.
@MainActor
private final class RecordingGitBranchDiffService: GitBranchDiffServiceProtocol {
    private(set) var folders: [URL] = []

    func listAvailableRefs(at repoPath: URL) throws -> GitRefs {
        folders.append(repoPath)
        return GitRefs(currentBranch: "main", branches: ["main"], tags: [])
    }

    func compareConfigWithBranch(
        repoPath _: URL,
        branch: String,
        configRelativePath _: String
    ) throws -> ConfigComparisonResult {
        throw GitBranchDiffError.configNotFoundOnBranch(branch: branch)
    }
}

@MainActor
struct GitBranchDiffViewTests {
    @Test("the branches on screen are those of the workspace opened after it", .timeLimit(.minutes(1)))
    func testFollowsTheWorkspace() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let workspaces = ["First", "Second"].map { base.appendingPathComponent($0) }
        for workspace in workspaces {
            try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
            // A folder with no Swift in it isn't opened.
            let file = workspace.appendingPathComponent("File.swift")
            try "let value = 1\n".write(to: file, atomically: true, encoding: .utf8)
        }

        let service = RecordingGitBranchDiffService()
        let container = DependencyContainer.createForTesting(gitBranchDiffService: service)
        try container.workspaceManager.openWorkspace(at: workspaces[0])
        let window = NSWindow(contentViewController: NSHostingController(rootView: SectionDetailView(
            selection: .constant(.branchDiff),
            searchText: .constant(""),
            selectedRuleId: .constant(nil),
            ruleBrowserViewModel: nil
        )
        .environment(\.ruleRegistry, container.ruleRegistry)
        .environment(\.dependencies, container)
        .frame(width: 900, height: 600)))
        defer { window.close() }
        window.isReleasedWhenClosed = false

        func waitForFolders(_ names: [String]) async {
            while service.folders.count < names.count, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(10))
            }
            #expect(service.folders.map(\.lastPathComponent) == names)
        }
        await waitForFolders(["First"])
        try container.workspaceManager.openWorkspace(at: workspaces[1])
        await waitForFolders(["First", "Second"])
    }

    @Test("GitBranchDiffView shows the not-a-git-repo empty state when given nil workspacePath")
    func testNotGitRepositoryEmptyState() async throws {
        let view = await MainActor.run {
            GitBranchDiffView(service: StubGitBranchDiffService(), workspacePath: nil)
        }

        let (hasHeader, hasBody) = try await MainActor.run {
            ViewHosting.expel()
            ViewHosting.host(view: view)
            defer { ViewHosting.expel() }
            let inspector = try view.inspect()
            return (
                (try? inspector.find(text: "Not a Git Repository")) != nil,
                (try? inspector.find(
                    text: "This workspace is not inside a git repository. Branch diff requires git."
                )) != nil
            )
        }

        #expect(hasHeader)
        #expect(hasBody)
    }
}
