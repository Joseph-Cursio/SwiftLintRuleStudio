import Foundation
import SwiftLintInProcessBackend
import SwiftLintRuleStudioCore
import Testing

/// A simulation lints the measured rule alone, in-process as with the CLI: the rule keeps what
/// the configs say about it, including a nested `only_rules` that leaves it out.
@MainActor
@Suite(.serialized)
struct InProcessOnlyRuleSimulationTests {
    private func makeWorkspace(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("InProcessOnlyRuleSimulationTests-\(UUID().uuidString)", isDirectory: true)
        for (path, content) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: url, atomically: true, encoding: .utf8)
        }
        return root
    }

    private func counts(
        _ ruleIds: [String],
        in root: URL,
        optIn: Set<String> = []
    ) async throws -> [String: RuleImpactResult] {
        let workspace = Workspace(path: root)
        let batch = try await ImpactSimulator(swiftLintCLI: SwiftLintInProcessActor()).simulateRules(
            ruleIds: ruleIds,
            workspace: workspace,
            baseConfigPath: workspace.configPath,
            classification: RuleClassification(optInRuleIds: optIn)
        )
        return Dictionary(uniqueKeysWithValues: batch.results.map { ($0.ruleId, $0) })
    }

    @Test("A rule linted alone keeps its settings and nested disables, and a nested only_rules keeps it off")
    func ruleAloneKeepsWhatTheConfigsSay() async throws {
        let long = "let aLineLongerThanTwenty = 1\nlet values: [Int] = []\nlet isEmpty = values.count == 0\n"
        let root = try makeWorkspace([
            ".swiftlint.yml": "disabled_rules:\n  - line_length\nline_length:\n  warning: 20\n",
            "A.swift": long,
            "Legacy/.swiftlint.yml": "disabled_rules:\n  - line_length\n",
            "Legacy/B.swift": long,
            "Strict/.swiftlint.yml": "only_rules:\n  - force_cast\n",
            "Strict/C.swift": long,
        ])
        defer { try? FileManager.default.removeItem(at: root) }

        let results = try await counts(["line_length", "empty_count"], in: root, optIn: ["empty_count"])

        #expect(results["line_length"]?.affectedFiles == ["A.swift"])
        #expect(results["empty_count"]?.affectedFiles == ["A.swift", "Legacy/B.swift"])
    }

    @Test(
        "A nested config SwiftLint can't use fails a simulation by name where it is needed, and only there",
        arguments: [
            "only_rules: [force_cast]\ndisabled_rules: [todo]\n",
            "variable_name: error\nidentifier_name: error\n",
            "line_length: [\n",
        ]
    )
    func unusableNestedConfig(nested: String) async throws {
        let files = [
            "A.swift": "let a = 1\n",
            "Vendor/.swiftlint.yml": nested,
            "Vendor/V.swift": "let v = 1\n",
            // With the same problem, but nothing to lint, so never the one SwiftLint stops on.
            "Docs/.swiftlint.yml": nested,
        ]
        let needed = try makeWorkspace(files)
        let excluded = try makeWorkspace(files.merging([".swiftlint.yml": "excluded: [Vendor]\n"]) { $1 })
        defer { [needed, excluded].forEach { try? FileManager.default.removeItem(at: $0) } }

        let failed = try await counts(["identifier_name"], in: needed)["identifier_name"]
        let counted = try await counts(["identifier_name"], in: excluded)["identifier_name"]

        guard case .failed(let reason) = failed?.measurement else {
            Issue.record("Not failed")
            return
        }
        #expect(reason?.hasPrefix("SwiftLint stops with an error on Vendor/.swiftlint.yml, so") == true)
        #expect(counted?.affectedFiles == ["A.swift"])
    }

    @Test("A nested config reached through a link is named as the workspace holds it", arguments: ["Link", "vendor"])
    func unusableNestedConfigByAnotherPath(included: String) async throws {
        let root = try makeWorkspace([
            ".swiftlint.yml": "included: [\(included)]\n",
            "Vendor/.swiftlint.yml": "line_length: [\n",
            "Vendor/V.swift": "let v = 1\n",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createSymbolicLink(
            atPath: root.appendingPathComponent("Link").path,
            withDestinationPath: "Vendor"
        )

        let failed = try await counts(["identifier_name"], in: root)["identifier_name"]

        guard case .failed(let reason) = failed?.measurement else {
            Issue.record("Not failed")
            return
        }
        #expect(reason?.hasPrefix("SwiftLint stops with an error on Vendor/.swiftlint.yml, so") == true)
    }
}
