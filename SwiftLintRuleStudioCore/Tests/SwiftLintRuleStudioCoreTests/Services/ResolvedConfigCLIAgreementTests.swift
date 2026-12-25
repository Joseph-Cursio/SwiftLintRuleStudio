//
//  ResolvedConfigCLIAgreementTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The Config Map's engine against the real swiftlint binary, for the root configurations the
//  built-in SwiftLint refuses to lint with, so the backend's agreement tests can't cover them:
//  one that uses `${PWD}`, one with a file SwiftLint can't read, and one SwiftLint refuses for how its
//  files name each other or for what is in them. Under `/private` it still applies the root config of such a one.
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
    nonisolated static let rules: Set<String> = ["todo", "force_cast", "empty_count"]
    nonisolated private static let defaults: Set<String> = ["todo", "force_cast"]
    nonisolated private static let source = """
        let list = [1]
        let isEmpty = list.count == 0
        let casted = (1 as Any) as! Int // TODO: check

        """
    nonisolated static let broken = "disabled_rules: [todo\n"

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
    /// The root config turns `todo` off and excludes a folder in each, and SwiftLint takes neither.
    nonisolated static let refused: [CLIAgreementCase] = [
        ("a cycle", "parent_config: ../base.yml\n", ["../base.yml": "parent_config: App/.swiftlint.yml\n"]),
        ("a config that names itself", "child_config: .swiftlint.yml\n", [:]),
        ("a second child", "parent_config: ../base.yml\n", ["../base.yml": "child_config: other.yml\n"]),
        ("a second parent", "child_config: last.yml\n", ["last.yml": "parent_config: ../other.yml\n"]),
        (
            "clashing lists in a parent",
            "parent_config: ../base.yml\n",
            ["../base.yml": "only_rules: [force_cast]\ndisabled_rules: [force_try]\n"]
        ),
        ("clashing lists of its own", "only_rules: [force_cast]\n", [:]),
        ("a rule set up under two names", "identifier_name: warning\nvariable_name: error\n", [:]),
        (
            "a rule set up under two names in a child",
            "child_config: last.yml\n",
            ["last.yml": "identifier_name: warning\nvariable_name: error\n"]
        ),
        (
            // Nothing answers there, so SwiftLint uses the copy.
            "a remote config that names a local one",
            "parent_config: http://127.0.0.1:1/base.yml\n",
            [".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_base.yml.yml": "child_config: last.yml\n"]
        ),
        (
            "a rule set up under two names, one through a merge key",
            "x: &x\n  variable_name: error\n<<: *x\nidentifier_name: warning\n",
            [:]
        ),
        ("two remote configs that name each other, pulled in from outside", "parent_config: ../base.yml\n", [
            "../base.yml": "parent_config: http://127.0.0.1:1/one.yml\n",
            ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_one.yml.yml":
                "parent_config: http://127.0.0.1:1/two.yml\n",
            ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_two.yml.yml":
                "child_config: http://127.0.0.1:1/one.yml\n",
        ]),
        (
            // SwiftLint would take the remote ones on some runs.
            "clashing lists of its own, and two remote configs that name each other",
            "parent_config: http://127.0.0.1:1/one.yml\nonly_rules: [force_cast]\n",
            [
                ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_one.yml.yml":
                    "parent_config: http://127.0.0.1:1/two.yml\n",
                ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_two.yml.yml":
                    "child_config: http://127.0.0.1:1/one.yml\n",
            ]
        ),
    ].map { name, root, files in
        CLIAgreementCase(
            name: name,
            files: files.merging([
                ".swiftlint.yml": root + "disabled_rules: [todo]\nexcluded: [Generated]\n",
                "Sub/.swiftlint.yml": "disabled_rules: [force_cast]\n",
            ]) { file, _ in file },
            reports: ["Sources": defaults, "Generated": defaults, "Sub": ["todo"]]
        )
    }

    /// What SwiftLint takes, though it looks much the same.
    nonisolated static let accepted: [CLIAgreementCase] = [
        (
            "two configs that name each other as parent and child",
            "parent_config: base.yml\n",
            ["base.yml": "child_config: .swiftlint.yml\n"]
        ),
        ("a parent in a folder that names the root as its child", "parent_config: config/base.yml\n", [
            "config/base.yml": "child_config: ../.swiftlint.yml\n",
        ]),
        ("two parents that name each other, the nearer one named by the root", "parent_config: one/base.yml\n", [
            "one/base.yml": "parent_config: ../two/top.yml\n",
            "two/top.yml": "child_config: ../one/base.yml\n",
        ]),
        ("a parent that names one that isn't there", "parent_config: ../base.yml\n", [
            "../base.yml": "parent_config: gone.yml\n",
        ]),
        ("a parent with nothing, or no text, for its own references", "parent_config: ../base.yml\nchild_config:\n", [
            "../base.yml": "child_config:\nparent_config: 1\n",
        ]),
        ("a remote config with nothing for its own references", "parent_config: http://127.0.0.1:1/base.yml\n", [
            ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_base.yml.yml": "child_config: ~\nparent_config:\n",
        ]),
        ("a remote child that names itself, pulled in from outside", "child_config: ../last.yml\n", [
            "../last.yml": "child_config: http://127.0.0.1:1/one.yml\n",
            ".swiftlint/RemoteConfigCache/v1/http___127.0.0.1_1_one.yml.yml":
                "child_config: http://127.0.0.1:1/one.yml\n",
        ]),
        (
            "a rule under two names, one in the rules block that older versions of the app wrote",
            "rules:\n  variable_name:\n    severity: warning\nidentifier_name: warning\n",
            [:]
        ),
        ("a nested config that names the root", "", ["Sources/.swiftlint.yml": "parent_config: ../.swiftlint.yml\n"]),
    ].map { name, root, files in
        let own = [".swiftlint.yml": root + "disabled_rules: [todo]\nexcluded: [Generated]\n"]
        return CLIAgreementCase(
            name: name,
            files: files.merging(own) { file, _ in file },
            reports: ["Sources": ["force_cast"], "Generated": [], "Sub": ["force_cast"]]
        )
    }
    nonisolated private static let everyCase = cases + refused + accepted
    nonisolated static let folders = ["Sources", "Generated", "Sub"]

    @Test("the resolved configuration reports in each folder what SwiftLint reports", arguments: everyCase)
    func agreesWithSwiftLint(_ testCase: CLIAgreementCase) async throws {
        try await expectAgreement(on: testCase, in: .cachesDirectory)
    }

    @Test("so it does under /private, where a refused root config applies by itself", arguments: refusedUnderPrivate)
    func agreesWithSwiftLintUnderPrivate(_ testCase: CLIAgreementCase) async throws {
        try await expectAgreement(on: testCase, in: FileManager.default.temporaryDirectory)
    }

    private func expectAgreement(on testCase: CLIAgreementCase, in place: URL) async throws {
        guard isSwiftLintAvailable() else { return }
        let (repository, workspace) = try makeWorkspace(testCase, in: place)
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

    /// SwiftLint runs in the workspace's folder, whose path has no symlink in it then.
    @Test("a workspace opened through a symlink to a folder above it is read the same", arguments: refused + accepted)
    func readsTheSameThroughSymlink(_ testCase: CLIAgreementCase) throws {
        let (repository, workspace) = try makeWorkspace(testCase)
        let link = repository.deletingLastPathComponent().appendingPathComponent("Link-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: link)
            try? FileManager.default.removeItem(at: repository)
        }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: repository)
        let linked = link.appendingPathComponent("App", isDirectory: true)

        let tree = ConfigTreeDiscovery().discover(in: workspace)
        #expect(ConfigTreeDiscovery().discover(in: linked).rootProblem == tree.rootProblem)
        let areUsed = try [workspace, linked].map { folder in
            let file = folder.appendingPathComponent(".swiftlint.yml")
            let config = try YAMLConfigurationEngine.parse(String(contentsOf: file, encoding: .utf8))
            return ConfigTreeDiscovery.linkedConfigs(of: config, at: file).areUsed
        }
        #expect(areUsed[0] == areUsed[1])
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

    /// The case's files in a fresh repository in `place`: the user's caches, or the temporary folder. That is under
    /// `/private`, where SwiftLint takes the workspace's own config for a nested one once its root configuration falls
    /// back to the defaults.
    private func makeWorkspace(
        _ testCase: CLIAgreementCase,
        in place: URL = .cachesDirectory
    ) throws -> (repository: URL, workspace: URL) {
        let repository = place.appendingPathComponent("ResolvedConfigCLIAgreement-\(UUID().uuidString)")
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
