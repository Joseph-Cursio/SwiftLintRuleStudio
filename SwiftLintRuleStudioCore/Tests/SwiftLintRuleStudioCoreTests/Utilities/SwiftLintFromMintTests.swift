import Foundation
import SwiftLintCLIBackend
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

/// Mint links what it installs into `~/.mint/bin`, which an app opened from the Finder doesn't have in its `PATH`.
struct SwiftLintFromMintTests {

    /// A SwiftLint that is only a link, as Mint makes it, in a home folder of its own.
    private static func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("MintHome-\(UUID().uuidString)")
        let build = home.appendingPathComponent(".mint/packages/github.com_realm_SwiftLint/build/0.65.1")
        let links = home.appendingPathComponent(".mint/bin")
        for folder in [build, links] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let command = build.appendingPathComponent("swiftlint")
        try "#!/bin/sh\necho \"mint $1\"\n".write(to: command, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)
        try FileManager.default.createSymbolicLink(
            at: links.appendingPathComponent("swiftlint"), withDestinationURL: command
        )
        return home
    }

    private static func makeCLI(
        home: URL, fileExists: @escaping SwiftLintFileExists
    ) async -> SwiftLintCLIActor {
        let cache = await MainActor.run { CacheManager.createForTesting() }
        return SwiftLintCLIActor(cacheManager: cache, fileExists: fileExists, homeDirectory: home)
    }

    @Test("a SwiftLint installed with Mint is found, and is the one that every command runs")
    func findsMint() async throws {
        let home = try Self.makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        // Hides the SwiftLint this Mac may have from Homebrew.
        let cli = await Self.makeCLI(home: home) { path in
            path.hasPrefix(home.path) && FileManager.default.fileExists(atPath: path)
        }

        #expect(try await cli.detectSwiftLintPath().path == home.path + "/.mint/bin/swiftlint")
        #expect(try await cli.getVersion() == "mint version")
        #expect(try await cli.executeRulesCommand() == Data("mint rules\n".utf8))
        let lint = try await cli.executeLintCommand(configPath: nil, workspacePath: home)
        #expect(lint == Data("mint lint\n".utf8))
    }

    @Test("Homebrew's SwiftLint is still the first choice")
    func homebrewComesFirst() async throws {
        let cli = await Self.makeCLI(home: URL(fileURLWithPath: "/Users/someone")) { _ in true }
        #expect(try await cli.detectSwiftLintPath().path == "/opt/homebrew/bin/swiftlint")
    }
}
