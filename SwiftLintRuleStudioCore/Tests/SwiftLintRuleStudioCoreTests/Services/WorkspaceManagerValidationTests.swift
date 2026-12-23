//
//  WorkspaceManagerValidationTests.swift
//  SwiftLintRuleStudioTests
//
//  Workspace validation tests
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct WorkspaceManagerValidationTests {
    @Test("WorkspaceManager accepts workspace with deep Swift file")
    func testWorkspaceWithDeepSwiftFile() async throws {
        let tempDir = TestTempDirectory.make("wsvalidation")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let nestedDir = tempDir.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        let swiftFile = nestedDir.appendingPathComponent("Test.swift")
        try "struct Test {}".write(to: swiftFile, atomically: true, encoding: .utf8)

        let currentWorkspace = try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            try manager.openWorkspace(at: tempDir)
            return manager.currentWorkspace
        }

        #expect(currentWorkspace != nil)
    }

    @Test("WorkspaceManager ignores .build Swift files when validating")
    func testWorkspaceIgnoresBuildDirectory() async throws {
        let tempDir = TestTempDirectory.make("wsvalidation")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let buildDir = tempDir.appendingPathComponent(".build", isDirectory: true)
        try FileManager.default.createDirectory(at: buildDir, withIntermediateDirectories: true)
        let swiftFile = buildDir.appendingPathComponent("Test.swift")
        try "struct Test {}".write(to: swiftFile, atomically: true, encoding: .utf8)

        await #expect(throws: WorkspaceError.self) {
            try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
                try manager.openWorkspace(at: tempDir)
            }
        }
    }

    @Test("WorkspaceManager refuses a folder with files in it but no Swift ones")
    func testWorkspaceWithoutSwiftFiles() async throws {
        let tempDir = TestTempDirectory.make("wsvalidation")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let docsDir = tempDir.appendingPathComponent("Docs", isDirectory: true)
        try FileManager.default.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try "# Notes".write(to: tempDir.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try "# Guide".write(to: docsDir.appendingPathComponent("Guide.md"), atomically: true, encoding: .utf8)

        await #expect(throws: WorkspaceError.self) {
            try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
                try manager.openWorkspace(at: tempDir)
            }
        }
    }

    /// Whether the app opens the folder at `path`, inside a temporary folder, when its only file is `file`.
    private func opens(_ path: String, withOnly file: String) async throws -> Bool {
        let tempDir = TestTempDirectory.make("wsvalidation")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let folder = tempDir.appendingPathComponent(path, isDirectory: true)
        let swiftFile = folder.appendingPathComponent(file)
        try FileManager.default.createDirectory(
            at: swiftFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try "struct Test {}".write(to: swiftFile, atomically: true, encoding: .utf8)

        return try await WorkspaceManagerTestHelpers.withWorkspaceManager { manager in
            do {
                try manager.openWorkspace(at: folder)
                return true
            } catch WorkspaceError.notASwiftProject {
                return false
            }
        }
    }

    @Test("a folder named like a build folder counts inside a project, and not above it (#288)",
          arguments: DefaultExclusions.directories)
    func excludedNameAboveTheProject(name: String) async throws {
        #expect(try await opens("\(name)/Project", withOnly: "Sources/Test.swift"))
        #expect(try await opens(name, withOnly: "Sources/Test.swift"))
        #expect(try await !opens("Project", withOnly: "Sources/\(name)/Test.swift"))
    }

    // The temporary folder is under /var, where macOS lists files as under /private/var.
    @Test("Swift files count down to two folders deep, under /var too (#288)", arguments: [
        ("Kit/Test.swift", true), ("Sources/Kit/Test.swift", true), ("Sources/Kit/Views/Test.swift", false),
    ])
    func depth(file: String, opens: Bool) async throws {
        #expect(try await self.opens("Project", withOnly: file) == opens)
    }
}
