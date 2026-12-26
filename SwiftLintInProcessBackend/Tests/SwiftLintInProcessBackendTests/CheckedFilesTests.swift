import Foundation
import SwiftLintFramework
@testable import SwiftLintInProcessBackend
import Testing

/// SwiftLint builds the root configuration from the text of its files that was checked, so a save that lands between
/// the check and SwiftLint's own reading can't end the app (#279).
struct CheckedFilesTests {
    private static let fatal = ["swiftlint_version: 0.0.1\n", "? [a, b]\n: c\n", "disabled_rules: [\n"]
    private static let remote = "http://127.0.0.1:9/base.yml"
    private static let remoteCopy = ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_9_base.yml.yml"

    private func write(_ text: String, to path: String, in workspace: URL) throws {
        let file = workspace.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// The root configuration of a workspace that holds `files`, with `afterCheck` run between the check of them and
    /// SwiftLint's loading.
    private func configuration(
        of files: [String: String],
        afterCheck: (URL) throws -> Void
    ) throws -> Configuration {
        SwiftLintInProcessActor.prepare()
        let workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("CheckedFilesTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: workspace) }
        for (path, text) in files {
            try write(text, to: path, in: workspace)
        }
        return try CurrentWorkingDirectory.$url.withValue(workspace) {
            try SwiftLintInProcessActor.withConfigurationCaches {
                let checked = try CheckedFiles(
                    root: workspace.appendingPathComponent(Configuration.defaultFileName),
                    loadedAs: Configuration.defaultFileName.url()
                )
                try afterCheck(workspace)
                return InProcessConfiguration.configuration(from: checked, configPath: nil).configuration
            }
        }
    }

    private func runs(_ rule: String, in configuration: Configuration) -> Bool {
        configuration.rules.contains { type(of: $0).identifier == rule }
    }

    @Test("The root config and those it pulls in apply as they were checked, whatever is saved over them", arguments: [
        ".swiftlint.yml", "base.yml", "strict.yml", remoteCopy,
    ])
    func rewrittenAfterTheCheck(path: String) throws {
        let parent = path == Self.remoteCopy ? Self.remote : "base.yml"
        let files = [
            ".swiftlint.yml": "parent_config: \(parent)\nchild_config: strict.yml\nexcluded: [Pods]\n",
            parent == Self.remote ? path : parent: "disabled_rules: [todo]\n",
            "strict.yml": "opt_in_rules: [empty_count]\n",
        ]
        for text in Self.fatal {
            let configuration = try configuration(of: files) { try write(text, to: path, in: $0) }
            #expect(!runs("todo", in: configuration))
            #expect(runs("empty_count", in: configuration))
            #expect(configuration.excludedPaths.map(\.lastPathComponent) == ["Pods"])
        }
    }

    @Test("A config that is deleted once it is checked still applies")
    func deletedAfterTheCheck() throws {
        let files = [".swiftlint.yml": "parent_config: base.yml\n", "base.yml": "disabled_rules: [todo]\n"]
        for path in files.keys {
            let configuration = try configuration(of: files) {
                try FileManager.default.removeItem(at: $0.appendingPathComponent(path))
            }
            #expect(!runs("todo", in: configuration))
        }
    }

    @Test("One that wasn't there for the check counts as missing", arguments: fatal)
    func createdAfterTheCheck(text: String) throws {
        let configuration = try configuration(of: [
            ".swiftlint.yml": "parent_config: base.yml\ndisabled_rules: [todo]\n",
        ]) { try write(text, to: "base.yml", in: $0) }
        #expect(!runs("todo", in: configuration))
    }
}
