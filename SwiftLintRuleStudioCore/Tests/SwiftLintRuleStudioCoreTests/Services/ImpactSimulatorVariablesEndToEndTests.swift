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

    /// `<base>/top/ws`, with `root` in its config and `more` in `more.yml`, and `<base>/kit` beside `top`,
    /// which a symlink in the workspace leads to when `isLinked`.
    private func makeWorkspace(below base: URL, root: String, more: String, isLinked: Bool) throws -> URL {
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try write(long, to: base.appending(path: "kit/K.swift"))
        for source in VariableLayout.sources {
            try write(long, to: workspace.appending(path: source))
        }
        for (name, text) in [(".swiftlint.yml", "line_length: 40\n" + root), ("more.yml", more)] {
            try write(text.replacingOccurrences(of: "<base>", with: base.path), to: workspace.appending(path: name))
        }
        if isLinked {
            try FileManager.default.createSymbolicLink(
                atPath: workspace.appending(path: "Sources/lnk").path,
                withDestinationPath: "../../../kit"
            )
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

    /// `<base>/top/ws` includes, or excludes, `<base>/kit`, and another config does the opposite, by
    /// another spelling: the copy stands for `top`, so `kit` has no place in it (#226).
    @Test("an inclusion above the workspace's parent that another config excludes is dropped", arguments: [
        ("included: [../../kit]\nchild_config: more.yml\n", "excluded: [\"<base>/kit\"]\n", false),
        ("excluded: [\"<base>/kit\"]\nparent_config: more.yml\n", "included: [../../kit]\n", false),
        ("excluded: [../../kit]\nparent_config: more.yml\n", "included: [\"<base>/kit\"]\n", false),
        ("excluded: [\"<base>/kit\"]\nparent_config: more.yml\n", "included: [\"<base>/kit\"]\n", false),
        ("included: [../../none]\nchild_config: more.yml\n", "excluded: [\"<base>/none\"]\n", false),
        ("included: [../../top/ws/Gen]\nchild_config: more.yml\n", "excluded: [\"<base>/top/ws/Gen\"]\n", false),
        // `kit` is copied, as a symlink in the workspace leads there.
        ("included: [../../kit]\nchild_config: more.yml\n", "excluded: [\"<base>/kit\"]\n", true),
    ])
    func cancelledInclusionAbove(root: String, linked: String, isLinked: Bool) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = try makeWorkspace(below: base, root: root, more: linked, isLinked: isLinked)
        let violations = root.contains("ws/Gen") ? ["Sources/A.swift"] : VariableLayout.sources
        try await expectAgreement(on: violations, in: workspace, base: base)
    }

    /// SwiftLint ignores case when it matches `excluded`, but not when it compares that with `included`:
    /// `<base>/TOP/ws/Gen` leaves `Gen` out, and an inclusion of `Gen` doesn't cancel it (#194).
    @Test("an exclusion that spells a folder above the workspace in another case is applied", arguments: [
        ("excluded: [../../KIT]\n", "", true, VariableLayout.sources),
        ("excluded: [\"<base>/Kit/k*\"]\n", "", true, VariableLayout.sources),
        ("excluded: [../../TOP/ws/Gen]\n", "", false, ["Sources/A.swift"]),
        ("excluded: [\"<base>/TOP/ws/Gen/\"]\n", "", false, ["Sources/A.swift"]),
        ("excluded: [\"<base>/TOP/*/Gen\"]\n", "", false, ["Sources/A.swift"]),
        ("excluded: [\"<base>/TOP/WS/gen\"]\n", "", false, ["Sources/A.swift"]),
        ("included: [Gen, Sources]\nparent_config: more.yml\n", "excluded: [\"<base>/TOP/ws/Gen\"]\n", false,
         ["Sources/A.swift"]),
        ("included: [../../TOP/ws/Gen]\nchild_config: more.yml\n", "excluded: [\"<base>/TOP/ws/Gen\"]\n", false,
         ["Sources/A.swift"]),
    ])
    func excludedInAnotherCase(root: String, more: String, isLinked: Bool, violations: [String]) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = try makeWorkspace(below: base, root: root, more: more, isLinked: isLinked)
        try await expectAgreement(on: violations, in: workspace, base: base)
    }

    /// Only SwiftLint's own walk tells that `lib` keeps it out of the loop `Lib` makes, so the simulation
    /// reads the copy's configs back to walk it too.
    @Test("a copy that is walked to check a loop takes an exclusion that spells a folder in another case")
    func excludedInAnotherCaseBesideLoop() async throws {
        guard isSwiftLintAvailable() else { return }
        let base = makeBase()
        defer { try? FileManager.default.removeItem(at: base) }
        let root = "excluded: [lib, ../../TOP/ws/Gen]\n"
        let workspace = try makeWorkspace(below: base, root: root, more: "", isLinked: false)
        try FileManager.default.createSymbolicLink(
            atPath: workspace.appending(path: "Lib").path,
            withDestinationPath: "."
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
