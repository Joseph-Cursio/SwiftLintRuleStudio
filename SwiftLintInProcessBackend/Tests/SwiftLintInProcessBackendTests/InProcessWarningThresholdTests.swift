import Foundation
@testable import SwiftLintInProcessBackend
import Testing

/// The error `swiftlint lint` adds to its report when a workspace has as many warnings as the
/// root config's `warning_threshold`, or more (#171). The expectations here are what
/// `swiftlint lint` reports for the same workspace.
@Suite(.serialized)
struct InProcessWarningThresholdTests {
    /// A workspace whose `Nested/A.swift` has one warning, a `todo`.
    private func makeWorkspace(config: String, nestedConfig: String? = nil) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("InProcessWarningThresholdTests-\(UUID().uuidString)", isDirectory: true)
        let nested = folder.appendingPathComponent("Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("let value = 1 // TODO: tidy\n".utf8).write(to: nested.appendingPathComponent("A.swift"))
        try Data(config.utf8).write(to: folder.appendingPathComponent(".swiftlint.yml"))
        if let nestedConfig {
            try Data(nestedConfig.utf8).write(to: nested.appendingPathComponent(".swiftlint.yml"))
        }
        return folder
    }

    /// The workspace analysis's report, less the violations in files.
    private func reportedWithoutFile(in workspace: URL) async throws -> [[String: Any]] {
        let data = try await SwiftLintInProcessActor().executeLintCommand(configPath: nil, workspacePath: workspace)
        let report = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        return report.filter { !($0["file"] is String) }
    }

    @Test("Reaching warning_threshold adds the error swiftlint lint adds")
    func reachingThresholdAddsError() async throws {
        let workspace = try makeWorkspace(config: "warning_threshold: 1\n")
        defer { try? FileManager.default.removeItem(at: workspace) }

        let reported = try await reportedWithoutFile(in: workspace)

        let error = try #require(reported.first)
        #expect(reported.count == 1)
        #expect(error["file"] is NSNull)
        #expect(error["line"] as? Int == 0)
        #expect(error["character"] as? Int == 0)
        #expect(error["rule_id"] as? String == "warning_threshold")
        #expect(error["type"] as? String == "Warning Threshold")
        #expect(error["severity"] as? String == "Error")
        #expect(error["reason"] as? String == "Number of warnings exceeded threshold of 1.")
    }

    /// `strict` leaves no warnings to count. The config's `lenient`, unlike the `--lenient`
    /// flag, doesn't hold the error back.
    @Test("The threshold counts the warnings left after the root's settings apply", arguments: [
        ("warning_threshold: 2\n", 0),
        ("warning_threshold: 1\nstrict: true\n", 0),
        ("warning_threshold: 1\nlenient: true\n", 1),
        ("warning_threshold: 0\nstrict: true\n", 1),
        ("disabled_rules:\n  - trailing_newline\n", 0),
    ])
    func countsWarningsLeft(config: String, expectedErrors: Int) async throws {
        let workspace = try makeWorkspace(config: config)
        defer { try? FileManager.default.removeItem(at: workspace) }

        #expect(try await reportedWithoutFile(in: workspace).count == expectedErrors)
    }

    @Test("Warnings the baseline holds don't count towards the threshold")
    func baselinedWarningsDoNotCount() async throws {
        let workspace = try makeWorkspace(config: "disabled_rules:\n  - trailing_newline\n")
        defer { try? FileManager.default.removeItem(at: workspace) }
        try BaselineWriter.write(of: workspace, to: workspace.appendingPathComponent("baseline.json"))
        try Data("warning_threshold: 1\nbaseline: baseline.json\n".utf8)
            .write(to: workspace.appendingPathComponent(".swiftlint.yml"))

        #expect(try await reportedWithoutFile(in: workspace).isEmpty)
    }

    @Test("A nested config's warning_threshold counts for nothing")
    func nestedThresholdIsIgnored() async throws {
        let workspace = try makeWorkspace(
            config: "disabled_rules:\n  - trailing_newline\n",
            nestedConfig: "warning_threshold: 1\n"
        )
        defer { try? FileManager.default.removeItem(at: workspace) }

        #expect(try await reportedWithoutFile(in: workspace).isEmpty)
    }
}
