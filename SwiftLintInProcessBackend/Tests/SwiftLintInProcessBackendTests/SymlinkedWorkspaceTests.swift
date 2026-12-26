import Foundation
@testable import SwiftLintInProcessBackend
import Testing

/// `swiftlint lint <path>` runs in the real folder of a workspace, also when `<path>` leads there through a symlink
/// (issue 349). What the tests expect is what SwiftLint 0.65.1 reports there.
@Suite(.serialized)
struct SymlinkedWorkspaceTests {
    private struct Report: Decodable {
        let file: String
        let ruleId: String
    }

    private static let source = "let list = [1]\nlet isEmpty = list.count == 0\n"
        + "let cast = (1 as Any) as! Int // TODO: it\n"
    private static let rules: Set<String> = ["todo", "force_cast", "empty_count"]

    /// The rules each folder of a workspace with `files` breaks, when it is opened through a symlink to the folder
    /// above it. It is in the user's caches: under `/private`, as the temporary folder is, some of this is so anyway.
    private func reports(
        _ files: [String: String],
        links: [String: String] = [:]
    ) throws -> [String: Set<String>] {
        let base = URL.cachesDirectory.appendingPathComponent("SymlinkedWorkspaceTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        var files = files
        for folder in ["Sources", "Generated", "Sub"] { files["\(folder)/File.swift"] = Self.source }
        for (path, content) in files {
            let file = base.appendingPathComponent("Real/App/\(path)")
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: file, atomically: true, encoding: .utf8)
        }
        let link = base.appendingPathComponent("Link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: base.appendingPathComponent("Real"))
        for (path, target) in links {
            try FileManager.default.createSymbolicLink(
                atPath: base.appendingPathComponent("Real/App/\(path)").path,
                withDestinationPath: target
            )
        }
        let data = try SwiftLintInProcessActor.lint(
            configPath: nil,
            workspacePath: link.appendingPathComponent("App", isDirectory: true)
        )
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode([Report].self, from: data)
            .filter { Self.rules.contains($0.ruleId) }
            .reduce(into: [:]) { reports, report in
                let folder = URL(fileURLWithPath: report.file).deletingLastPathComponent().lastPathComponent
                reports[folder, default: []].insert(report.ruleId)
            }
    }

    @Test("excluded keeps files out, and a folder's config counts")
    func excluded() throws {
        let reports = try reports([
            ".swiftlint.yml": "disabled_rules: [todo]\nopt_in_rules: [empty_count]\nexcluded: [Generated]\n",
            "Sub/.swiftlint.yml": "disabled_rules: [force_cast]\n",
        ])
        #expect(reports == ["Sources": ["force_cast", "empty_count"], "Sub": ["empty_count"]])
    }

    @Test("a root config that SwiftLint refuses for what it pulls in applies by itself, without excluded")
    func refusedRootConfig() throws {
        let reports = try reports([
            ".swiftlint.yml": "parent_config: base.yml\ndisabled_rules: [todo]\nopt_in_rules: [empty_count]\n"
                + "excluded: [Generated]\n",
            "base.yml": "parent_config: .swiftlint.yml\n",
            "Sub/.swiftlint.yml": "disabled_rules: [force_cast]\n",
        ])
        #expect(reports == [
            "Sources": ["force_cast", "empty_count"],
            "Generated": ["force_cast", "empty_count"],
            "Sub": ["todo"],
        ])
    }

    /// A config above the workspace may be one that the sandboxed app can't read, which would stop the lint.
    @Test("without a config of its own, the project gets no config from above it")
    func noConfig() throws {
        let everything = Self.rules.subtracting(["empty_count"])
        let reports = try reports(["../.swiftlint.yml": "swiftlint_version: 0.0.1\n"])
        #expect(reports == ["Sources": everything, "Generated": everything, "Sub": everything])
    }

    @Test("the advice about a looping link is to exclude it, and that works")
    func loopingLink() throws {
        let links = ["Sources/loop": ".."]
        #expect(throws: SymlinkLoopError.loop("Sources/loop", exclusion: .link("Sources/loop"))) {
            _ = try reports([".swiftlint.yml": "excluded: [Generated]\n"], links: links)
        }
        let reports = try reports([".swiftlint.yml": "excluded: [Generated, Sources/loop]\n"], links: links)
        #expect(Set(reports.keys) == ["Sources", "Sub"])
    }
}
