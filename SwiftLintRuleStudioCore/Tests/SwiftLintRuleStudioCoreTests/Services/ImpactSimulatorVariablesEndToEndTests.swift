//
//  ImpactSimulatorVariablesEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A simulation reads a path with an environment variable as SwiftLint does (#181): each layout is
//  linted by the real swiftlint binary, in the workspace and in the simulation's copy of it.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

/// A workspace whose `line_length` a path with a variable decides.
nonisolated struct VariableLayout: Sendable, CustomTestStringConvertible {
    let testDescription: String
    /// Each config, by its path from the workspace. `<base>` stands for the folder that holds the
    /// workspace, written from the home folder.
    let configs: [String: String]
    /// The files with a violation. Each of ``sources``, and `../Kit/K.swift`, has a line of 63 characters.
    let violations: [String]

    static let sources = ["Gen/G.swift", "Sources/A.swift"]

    static let all: [Self] = [
        Self(
            testDescription: "parent_config from ${PWD}",
            configs: [".swiftlint.yml": "parent_config: ${PWD}/base.yml\n", "base.yml": "line_length: 40\n"],
            violations: sources
        ),
        Self(
            testDescription: "child_config from ${PWD}",
            configs: [".swiftlint.yml": "child_config: ${PWD}/more.yml\n", "more.yml": "line_length: 40\n"],
            violations: sources
        ),
        Self(
            testDescription: "parent_config from ${PWD} in a config outside the workspace",
            configs: [
                ".swiftlint.yml": "parent_config: ${PWD}/../Shared/base.yml\n",
                "../Shared/base.yml": "parent_config: ${PWD}/base.yml\n",
                "base.yml": "line_length: 40\nexcluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "parent_config with a variable part way",
            configs: [
                ".swiftlint.yml": "parent_config: ../${USER}/${USER}.yml\n",
                "../${USER}/${USER}.yml": "line_length: 40\n",
            ],
            violations: sources
        ),
        Self(
            testDescription: "parent_config from ${PWD} that isn't there",
            configs: [".swiftlint.yml": "parent_config: ${PWD}/../.swiftlint.yml\nline_length: 40\n"],
            violations: sources
        ),
        Self(
            testDescription: "parent_config from ${HOME}, whose own excluded is from there too",
            configs: [
                ".swiftlint.yml": "parent_config: ${HOME}/<base>/Shared/base.yml\n",
                "../Shared/base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "parent_config and child_config from ~/",
            configs: [
                ".swiftlint.yml": "parent_config: ~/<base>/base.yml\nchild_config: ~/<base>/ws/more.yml\n",
                "../base.yml": "line_length: 40\n",
                "more.yml": "excluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included from ${HOME}, beside the workspace and in it",
            configs: [
                ".swiftlint.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/Kit\n  - ${HOME}/<base>/ws/Sources\n",
            ],
            violations: ["../Kit/K.swift", "Sources/A.swift"]
        ),
        Self(
            testDescription: "included from ${HOME}, beside something excluded",
            configs: [
                ".swiftlint.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/ws\nexcluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        // SwiftLint compares the two as URLs, which tell `Gen/` from `Gen`.
        Self(
            testDescription: "included from ${HOME} with a trailing slash, which a parent's exclusion survives",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nincluded:\n  - ${HOME}/<base>/ws/Gen/\n  - Sources\n",
                "base.yml": "line_length: 40\nexcluded:\n  - Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included from ${HOME} that is its config's own folder, which cancels an exclusion",
            configs: [
                ".swiftlint.yml": "child_config: ../Kit/k.yml\nincluded: [Sources]\nexcluded: [../Kit]\n",
                "../Kit/k.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/Kit\n",
            ],
            violations: ["../Kit/K.swift", "Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded from ${HOME} with a trailing slash, which an inclusion survives",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nexcluded:\n  - ${HOME}/<base>/ws/Gen/\n",
                "base.yml": "line_length: 40\nincluded: [Gen, Sources]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        // SwiftLint reads a config from its folder as another config spells it, and minds case when it
        // compares what the two include and exclude (#224).
        Self(
            testDescription: "parent_config from ${HOME} in another case, whose exclusion an inclusion cancels",
            configs: [
                ".swiftlint.yml": "parent_config: ${HOME}/<base>/WS/base.yml\nincluded: [Gen, Sources]\n",
                "base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n",
            ],
            violations: sources
        ),
        Self(
            testDescription: "relative parent_config in another case, whose exclusion an inclusion cancels",
            configs: [
                ".swiftlint.yml": "parent_config: ../WS/base.yml\nincluded: [Gen, Sources]\n",
                "base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n",
            ],
            violations: sources
        ),
        Self(
            testDescription: "parent_config in another case, whose exclusion in that case an inclusion doesn't cancel",
            configs: [
                ".swiftlint.yml": "parent_config: ../WS/base.yml\nincluded: [Gen, Sources]\n",
                "base.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/WS/Gen\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "a config that is both parent and child, in two cases, whose inclusion is one folder",
            configs: [
                ".swiftlint.yml": "parent_config: base.yml\nchild_config: ../WS/base.yml\n",
                "base.yml": "line_length: 40\nincluded:\n  - ${HOME}/<base>/ws/Sources\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        // The exclusion drops the inclusion, so the whole workspace is linted (#206).
        Self(
            testDescription: "child_config that excludes its own folder from ${HOME}, which the workspace includes",
            configs: [
                ".swiftlint.yml": "child_config: ../Kit/k.yml\nincluded: [../Kit]\nexcluded: [Nope]\n",
                "../Kit/k.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/Kit\n",
            ],
            violations: sources
        ),
        // It follows a link past a `..` in an absolute path, but not in a relative one.
        Self(
            testDescription: "included from ${HOME} by a link past a `..`",
            configs: [".swiftlint.yml": "line_length: 40\nincluded: [\"${HOME}/<base>/ws/../Lnk\"]\nexcluded: [Gen]\n"],
            violations: ["../Kit/K.swift"]
        ),
        Self(
            testDescription: "included from ${PWD} by a link past a `..`",
            configs: [".swiftlint.yml": "line_length: 40\nincluded: [\"${PWD}/../Lnk\"]\nexcluded: [Gen]\n"],
            violations: ["../Kit/K.swift"]
        ),
        Self(
            testDescription: "excluded from ${PWD} by a link past a `..`",
            configs: [
                ".swiftlint.yml": "line_length: 40\nincluded: [../Kit, Sources]\nexcluded: [\"${PWD}/../Lnk\"]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "parent_config from ${PWD} by a link past a `..`",
            configs: [
                ".swiftlint.yml": "parent_config: ${PWD}/../Deep/Lnk/base.yml\n",
                "../Kit/base.yml": "line_length: 40\nincluded: [../ws/Sources]\n",
            ],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included pattern from ${PWD}",
            configs: [".swiftlint.yml": "line_length: 40\nincluded:\n  - ${PWD}/*/A.swift\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded from ${HOME}",
            configs: [".swiftlint.yml": "line_length: 40\nexcluded:\n  - ${HOME}/<base>/ws/Gen\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "included with a variable part way",
            configs: [".swiftlint.yml": "line_length: 40\nincluded:\n  - ../${USER}/../ws/Sources\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "baseline from ${PWD}",
            configs: [".swiftlint.yml": "line_length: 40\nbaseline: ${PWD}/gen.json\n"],
            violations: ["Sources/A.swift"]
        ),
        Self(
            testDescription: "baseline from ${HOME}",
            configs: [".swiftlint.yml": "line_length: 40\nbaseline: ${HOME}/<base>/ws/gen.json\n"],
            violations: ["Sources/A.swift"]
        ),
    ]
}

// SwiftLintCLIActor is an actor; CacheManager trips a Swift 6 false positive, so (as in
// ImpactSimulatorShadowEndToEndTests) the struct is marked @MainActor.
@MainActor
struct ImpactSimulatorVariablesEndToEndTests {

    // MARK: - Helpers

    nonisolated private func isSwiftLintAvailable() -> Bool {
        ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint"]
            .contains { FileManager.default.fileExists(atPath: $0) }
    }

    /// A folder in the user's caches, which `${HOME}` leads to, as it doesn't to the temp folder.
    private func makeBase() -> URL {
        URL.cachesDirectory.appending(path: "VariablesEndToEndTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `<base>/ws`, with `layout`'s configs and a baseline of `Gen`'s violation.
    private func makeWorkspace(_ layout: VariableLayout, in base: URL) throws -> URL {
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        for source in VariableLayout.sources + ["../Kit/K.swift"] {
            try write(long, to: workspace.appending(path: source).standardizedFileURL)
        }
        for (link, destination) in [("Lnk", "Kit"), ("Deep/Lnk", "../Kit")] {
            let path = base.appending(path: link)
            let folder = path.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(atPath: path.path, withDestinationPath: destination)
        }
        let home = try #require(ProcessInfo.processInfo.environment["HOME"])
        try #require(base.path.hasPrefix(home + "/"))
        for (path, text) in layout.configs {
            let filled = ConfigPathVariables.fill(path, workspaceRoot: workspace)
            try #require(!filled.contains("$"), "USER isn't set")
            let file = workspace.appending(path: filled)
            let fromHome = String(base.path.dropFirst(home.count + 1))
            try write(text.replacingOccurrences(of: "<base>", with: fromHome), to: file.standardizedFileURL)
        }
        return workspace
    }

    private func makeCLI(in base: URL) throws -> SwiftLintCLIActor {
        let caches = base.appending(path: "cache", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        return SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: caches))
    }

    /// `files`, each relative to the workspace or absolute, by their paths from it.
    private func relative(_ files: [String], to workspace: URL) -> [String] {
        files.map { file in
            file.hasPrefix("/") ? ConfigTreeDiscovery.path(of: URL(fileURLWithPath: file), from: workspace) : file
        }
        .sorted()
    }

    /// SwiftLint's own baseline of the violation in `Gen/G.swift`, at `gen.json`.
    private func writeBaseline(in workspace: URL) throws {
        let config = workspace.appending(path: "make-baseline.yml")
        try write("only_rules: [line_length]\nline_length: 40\nincluded: [Gen]\n", to: config)
        let make = Process()
        make.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        make.arguments = [
            "swiftlint", "lint", "--quiet", "--no-cache", "--config", config.lastPathComponent,
            "--write-baseline", "gen.json",
        ]
        make.currentDirectoryURL = workspace
        make.standardOutput = FileHandle.nullDevice
        make.standardError = FileHandle.nullDevice
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        make.environment = environment
        try make.run()
        make.waitUntilExit()
        try FileManager.default.removeItem(at: config)
    }

    // MARK: - Tests

    @Test("a simulation counts what SwiftLint reports where a path holds a variable", arguments: VariableLayout.all)
    func agreesWithSwiftLint(_ layout: VariableLayout) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = try makeWorkspace(layout, in: base)
        try writeBaseline(in: workspace)
        try await expectAgreement(on: layout.violations, in: workspace, base: base)
    }

    @Test("a parent_config reached by a relative path through /private has its absolute paths followed", arguments: [
        ("excluded: [\"<ws>/Gen\"]\n", ["Sources/A.swift"]),
        ("included: [\"<ws>/Gen\"]\n", ["Gen/G.swift"]),
        ("parent_config: <ws>/top.yml\n", VariableLayout.sources),
        ("parent_config: <beside>/top.yml\n", VariableLayout.sources),
    ])
    func parentThroughPrivate(paths: String, violations: [String]) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = makeBase()
        let beside = URL(fileURLWithPath: "/private/tmp/" + base.lastPathComponent, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: base)
            try? FileManager.default.removeItem(at: beside)
        }
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        for source in VariableLayout.sources {
            try write(long, to: workspace.appending(path: source))
        }
        try write("line_length: 40\n", to: workspace.appending(path: "top.yml"))
        try write("line_length: 40\n", to: beside.appending(path: "top.yml"))
        let filled = paths
            .replacingOccurrences(of: "<ws>", with: workspace.path)
            .replacingOccurrences(of: "<beside>", with: "/tmp/" + base.lastPathComponent)
        let setting = paths.contains("parent_config") ? "" : "line_length: 40\n"
        try write(setting + filled, to: beside.appending(path: "base.yml"))
        let climb = workspace.path.split(separator: "/").map { _ in "../" }.joined()
        try write(
            "parent_config: \(climb)private/tmp/\(base.lastPathComponent)/base.yml\n",
            to: workspace.appending(path: ".swiftlint.yml")
        )
        try await expectAgreement(on: violations, in: workspace, base: base)
    }

    @Test("an exclusion from ${PWD} reaches an outside folder that only a symlink leads to")
    func excludesFolderBehindLink() async throws {
        guard isSwiftLintAvailable() else { return }
        let base = makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try write(long, to: base.appending(path: "kit/B.swift"))
        try write(long, to: workspace.appending(path: "Sources/A.swift"))
        try write(
            "line_length: 40\nexcluded:\n  - ${PWD}/../../kit\n",
            to: workspace.appending(path: ".swiftlint.yml")
        )
        try FileManager.default.createSymbolicLink(
            atPath: workspace.appending(path: "Sources/lnk").path,
            withDestinationPath: "../../../kit"
        )
        try await expectAgreement(on: ["Sources/A.swift"], in: workspace, base: base)
    }

    /// Expects SwiftLint and a simulation both to find `line_length` broken in `violations`.
    private func expectAgreement(on violations: [String], in workspace: URL, base: URL) async throws {
        let cli = try makeCLI(in: base)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(relative(files, to: workspace) == violations)

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(relative(Array(result.affectedFiles), to: workspace) == violations)
    }
}
