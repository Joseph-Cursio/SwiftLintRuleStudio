//
//  ResolvedConfigCLIAgreementTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The Config Map's engine against the real swiftlint binary, for the root configurations the
//  built-in SwiftLint refuses to lint with, so the backend's agreement tests can't cover them:
//  one that uses `${PWD}`, and one with a file SwiftLint can't read.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

/// Configs in and around a workspace at `Repo/App`, each by its path from the workspace.
struct CLIAgreementCase: Sendable, CustomTestStringConvertible {
    let name: String
    let files: [String: String]
    /// The rules of ``ResolvedConfigCLIAgreementTests/rules`` that report in each folder,
    /// as SwiftLint 0.65.1 lints it.
    let reports: [String: Set<String>]

    var testDescription: String { name }
}

@MainActor
struct ResolvedConfigCLIAgreementTests {
    /// Rules each folder's Swift file breaks: two SwiftLint runs by default, and an opt-in one.
    nonisolated private static let rules: Set<String> = ["todo", "force_cast", "empty_count"]
    nonisolated private static let defaults: Set<String> = ["todo", "force_cast"]
    nonisolated private static let source = """
        let list = [1]
        let isEmpty = list.count == 0
        let casted = (1 as Any) as! Int // TODO: check

        """
    nonisolated private static let broken = "disabled_rules: [todo\n"

    nonisolated static let cases: [CLIAgreementCase] = [
        CLIAgreementCase(
            name: "${PWD} in a config outside the workspace names the workspace",
            files: [
                ".swiftlint.yml": "parent_config: ../Shared/base.yml\n",
                "../Shared/base.yml": "excluded: [\"${PWD}/Generated\"]\n",
            ],
            reports: ["Sources": defaults, "Generated": [], "Sub": defaults]
        ),
        CLIAgreementCase(
            name: "${PWD} in included, and in the root config's excluded",
            files: [".swiftlint.yml": "included: [\"${PWD}/Sources\", Sub]\nexcluded: [\"${PWD}/Sub\"]\n"],
            reports: ["Sources": defaults, "Generated": [], "Sub": []]
        ),
        CLIAgreementCase(
            name: "${PWD} in the parent_config itself",
            files: [
                ".swiftlint.yml": "parent_config: ${PWD}/../Shared/base.yml\n",
                "../Shared/base.yml": "opt_in_rules: [empty_count]\ndisabled_rules: [todo]\n",
            ],
            reports: Dictionary(uniqueKeysWithValues: folders.map { ($0, ["empty_count", "force_cast"]) })
        ),
        CLIAgreementCase(
            name: "A parent_config that isn't YAML costs the root config too, its excluded included",
            files: [
                ".swiftlint.yml": "parent_config: ../Shared/base.yml\nopt_in_rules: [empty_count]\n"
                    + "disabled_rules: [force_cast]\nexcluded: [Generated]\n",
                "../Shared/base.yml": broken,
                "Sub/.swiftlint.yml": "disabled_rules: [todo]\n",
            ],
            reports: ["Sources": defaults, "Generated": defaults, "Sub": ["force_cast"]]
        ),
        CLIAgreementCase(
            name: "Beside a child_config that isn't YAML, one in a folder applies in that folder alone",
            files: [
                ".swiftlint.yml": "child_config: Sub/.swiftlint.yml\nopt_in_rules: [empty_count]\n",
                "Sub/.swiftlint.yml": "child_config: ../strict.yml\ndisabled_rules: [todo]\n",
                "strict.yml": broken,
            ],
            reports: ["Sources": defaults, "Generated": defaults, "Sub": ["force_cast"]]
        ),
        CLIAgreementCase(
            name: "A root config that isn't YAML leaves the defaults, and nested configs on top",
            files: [".swiftlint.yml": broken, "Sub/.swiftlint.yml": "opt_in_rules: [empty_count]\n"],
            reports: ["Sources": defaults, "Generated": defaults, "Sub": rules]
        ),
        CLIAgreementCase(
            name: "A parent_config that is YAML but no mapping is an empty one",
            files: [
                ".swiftlint.yml": "parent_config: ../Shared/base.yml\ndisabled_rules: [todo]\nexcluded: [Generated]\n",
                "../Shared/base.yml": "- todo\n",
            ],
            reports: ["Sources": ["force_cast"], "Generated": [], "Sub": ["force_cast"]]
        ),
    ]
    nonisolated private static let folders = ["Sources", "Generated", "Sub"]

    @Test("the resolved configuration reports in each folder what SwiftLint reports", arguments: cases)
    func agreesWithSwiftLint(_ testCase: CLIAgreementCase) async throws {
        guard isSwiftLintAvailable() else { return }
        let (repository, workspace) = try makeWorkspace(testCase)
        defer { try? FileManager.default.removeItem(at: repository) }

        #expect(try await swiftLintReports(in: workspace) == testCase.reports)

        let tree = ConfigTreeDiscovery().discover(in: workspace)
        for folder in Self.folders {
            let resolved = ResolvedConfigurationEngine().resolve(
                at: workspace.appendingPathComponent(folder, isDirectory: true),
                in: tree
            )
            #expect(expectedReports(in: folder, from: resolved) == testCase.reports[folder], "\(folder)")
        }
    }

    /// The rules that report in `folder` if SwiftLint lints as `resolved` says.
    private func expectedReports(in folder: String, from resolved: ResolvedConfiguration) -> Set<String> {
        let included = resolved.included.map(\.value)
        guard included.isEmpty || included.contains(folder),
              !resolved.excluded.map(\.value).contains(folder) else { return [] }
        return Self.defaults
            .union(resolved.optInRules.map(\.identifier))
            .subtracting(resolved.disabledRules.map(\.identifier))
    }

    private func swiftLintReports(in workspace: URL) async throws -> [String: Set<String>] {
        struct Report: Decodable {
            let file: String?
            let ruleId: String
        }
        let cache = workspace.appendingPathComponent("../cache", isDirectory: true).standardizedFileURL
        let data = try await SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: cache))
            .executeLintCommand(configPath: nil, workspacePath: workspace)
        var reports = Dictionary(uniqueKeysWithValues: Self.folders.map { ($0, Set<String>()) })
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        for report in try decoder.decode([Report].self, from: data) where Self.rules.contains(report.ruleId) {
            let folder = try #require(report.file.map { URL(fileURLWithPath: $0).deletingLastPathComponent() })
            reports[folder.lastPathComponent, default: []].insert(report.ruleId)
        }
        return reports
    }

    /// The case's files in a fresh repository in the user's caches, not the temporary folder:
    /// that is under `/private`, where SwiftLint takes the workspace's own config for a nested
    /// one once its root configuration falls back to the defaults.
    private func makeWorkspace(_ testCase: CLIAgreementCase) throws -> (repository: URL, workspace: URL) {
        let caches = try #require(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)
        let repository = caches.appendingPathComponent("ResolvedConfigCLIAgreement-\(UUID().uuidString)")
        let workspace = repository.appendingPathComponent("App", isDirectory: true)
        var files = testCase.files
        for folder in Self.folders { files["\(folder)/File.swift"] = Self.source }
        for (path, content) in files {
            let file = workspace.appendingPathComponent(path).standardizedFileURL
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: file, atomically: true, encoding: .utf8)
        }
        return (repository, workspace)
    }

    nonisolated private func isSwiftLintAvailable() -> Bool {
        ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint"]
            .contains { FileManager.default.fileExists(atPath: $0) }
    }
}
