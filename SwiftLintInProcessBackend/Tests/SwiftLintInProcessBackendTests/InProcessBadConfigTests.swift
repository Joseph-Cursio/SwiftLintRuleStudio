import Foundation
import SwiftLintCLISeam
@testable import SwiftLintInProcessBackend
import Testing

/// Configs that crash or end `swiftlint` itself. In-process that would be the app, so the lint
/// fails with an error that names the file instead (#177).
struct InProcessBadConfigTests {
    private static let remote = "http://127.0.0.1:9/base.yml"

    /// Lints a workspace holding `files`, by path, and returns the config file its error blames.
    private func blamedFile(linting files: [String: String]) throws -> String? {
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("InProcessBadConfigTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        for (path, text) in files.merging(["Sample.swift": "let value = 1\n"], uniquingKeysWith: { $1 }) {
            let file = workspace.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        do {
            _ = try SwiftLintInProcessActor.lint(configPath: nil, workspacePath: workspace)
            return nil
        } catch let error as InProcessConfigurationError {
            return error.configurationFile?.lastPathComponent
        }
    }

    @Test("A key that is a list or a mapping is an error", arguments: [
        "? [a, b]\n: c\n", "{a: b}: c\n", "file_name:\n  ? - a\n  : b\n", "excluded:\n  - [a]: b\n",
    ])
    func unusableKey(config: String) throws {
        #expect(try blamedFile(linting: [".swiftlint.yml": config]) == ".swiftlint.yml")
        let root = "parent_config: base.yml\n"
        #expect(try blamedFile(linting: [".swiftlint.yml": root, "base.yml": config]) == "base.yml")
    }

    /// The lint runs in a detached task, as the app's do, whose stack is small (#279).
    @Test("A config nested too deeply is an error, and one that isn't quite is linted", arguments: [500, 101, 99])
    func deepNesting(levels: Int) async throws {
        let config = "a: " + String(repeating: "[", count: levels) + String(repeating: "]", count: levels) + "\n"
        for path in [".swiftlint.yml", "base.yml", "Nested/.swiftlint.yml"] {
            let files = [".swiftlint.yml": "parent_config: base.yml\n", "Nested/Inner.swift": "let inner = 1\n"]
                .merging([path: config]) { $1 }
            let blamed = try await Task.detached { try blamedFile(linting: files) }.value
            #expect(blamed == (levels > 100 ? URL(fileURLWithPath: path).lastPathComponent : nil))
        }
    }

    /// The app has no network access, so SwiftLint reads the copy an earlier `swiftlint` run left.
    @Test("A remote config's saved copy that SwiftLint would quit on is an error", arguments: [
        "swiftlint_version: 0.0.1\n", "? [a, b]\n: c\n",
    ])
    func remoteCopy(config: String) throws {
        let base = "http___127.0.0.1_9_base.yml.yml"
        let middle = "http___127.0.0.1_9_middle.yml.yml"
        let cache = ".swiftlint/RemoteConfigCache/v1/"
        let root = "parent_config: \(Self.remote)\n"
        #expect(try blamedFile(linting: [".swiftlint.yml": root, cache + base: config]) == base)
        // And one that a remote config names in turn.
        #expect(try blamedFile(linting: [
            ".swiftlint.yml": "child_config: http://127.0.0.1:9/middle.yml\n",
            cache + middle: root,
            cache + base: config,
        ]) == base)
    }

    @Test("A remote config's saved copy that names a local config doesn't fail the lint, as in SwiftLint")
    func remoteCopyNamingLocalConfig() throws {
        #expect(try blamedFile(linting: [
            ".swiftlint.yml": "parent_config: \(Self.remote)\n",
            ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_9_base.yml.yml": "parent_config: local.yml\n",
            ".swiftlint/RemoteConfigCache/v1/local.yml": "swiftlint_version: 0.0.1\n",
        ]) == nil)
    }
}
