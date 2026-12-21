//
//  SimulationWorkspaceRepeatedConfigTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A mirror where a link leads SwiftLint to the root config from another path.
//  SwiftLint takes it for a nested config there, and once a rule is on in it, it is on there too.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

/// A workspace `ws` and folders beside it, and what `swiftlint lint` 0.65.1 reports `identifier_name`
/// for once it is turned on in the root configuration.
nonisolated struct RepeatedConfig: Sendable, CustomTestStringConvertible {
    static let off = "disabled_rules:\n  - identifier_name\n"
    static let throughLink = "included:\n  - ../kit/Up/Sources\n"

    let testDescription: String
    /// By their paths from the base folder; `.swiftlint.yml` in each.
    let configs: [String: String]
    let links: [String: String]
    /// Besides `ws/Sources/A.swift`.
    var files: [String] = []
    let reported: [String]

    static let all: [Self] = [
        Self(
            testDescription: "a folder link back to the workspace, below a config that turns the rule off (#197)",
            configs: ["ws": throughLink, "": off],
            links: ["kit/Up": "../ws"],
            reported: ["kit/Up/Sources/A.swift"]
        ),
        Self(
            testDescription: "the same, for a file `included` names",
            configs: ["ws": "included:\n  - ../kit/Up/Sources/A.swift\n", "": off],
            links: ["kit/Up": "../ws"],
            reported: ["kit/Up/Sources/A.swift"]
        ),
        Self(
            testDescription: "the same, `included` naming the link itself",
            configs: ["ws": "included:\n  - ../kit/Up\n", "": off],
            links: ["kit/Up": "../ws"],
            reported: ["kit/Up/Sources/A.swift"]
        ),
        Self(
            testDescription: "the root config turns the rule off itself",
            configs: ["ws": throughLink + off, "": off],
            links: ["kit/Up": "../ws"],
            reported: ["kit/Up/Sources/A.swift"]
        ),
        Self(
            testDescription: "the whole workspace through a link to the folder holding it",
            configs: ["ws": "included:\n  - ../kit/Up/ws\n" + off],
            links: ["kit/Up": ".."],
            reported: ["kit/Up/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "a config that is a link to the root config",
            configs: ["ws": "included:\n  - ../kit\n" + off, "": off],
            links: ["kit/.swiftlint.yml": "../ws/.swiftlint.yml"],
            files: ["kit/K.swift"],
            reported: ["kit/K.swift"]
        ),
        Self(
            testDescription: "a link to a link to the root config, in a nested folder",
            configs: ["ws": off],
            links: [
                "ws/Sources/In/.swiftlint.yml": "../../../kit/.swiftlint.yml",
                "kit/.swiftlint.yml": "../ws/.swiftlint.yml",
            ],
            files: ["ws/Sources/In/B.swift", "kit/K.swift"],
            reported: ["ws/Sources/A.swift", "ws/Sources/In/B.swift"]
        ),
        Self(
            testDescription: "a link to the root config that spells its folder and name in another case",
            configs: ["ws": "included:\n  - ../kit\n" + off, "": off],
            links: ["kit/.swiftlint.yml": "../WS/.SwiftLint.yml"],
            files: ["kit/K.swift"],
            reported: ["kit/K.swift"]
        ),
        // Enable leaves the parent config as it is.
        Self(
            testDescription: "a config that is a link to the parent config",
            configs: [
                "ws": "included:\n  - Sources\n  - ../kit\nparent_config: ../base/.swiftlint.yml\n"
                    + "only_rules:\n  - line_length\n",
                "base": off,
            ],
            links: ["kit/.swiftlint.yml": "../base/.swiftlint.yml"],
            files: ["kit/K.swift"],
            reported: ["ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "a parent config that is a link to the root config",
            configs: ["ws": "included:\n  - ../kit\nparent_config: ../.swiftlint.yml\n" + off],
            links: [".swiftlint.yml": "ws/.swiftlint.yml"],
            files: ["kit/K.swift"],
            reported: ["kit/K.swift"]
        ),
        // Enable puts a file in the link's place, and leaves the one it leads to as it is.
        Self(
            testDescription: "a root config that is a link to one that turns the rule off beside the workspace",
            configs: ["": "included:\n  - Sources\n  - ../kit\n" + off],
            links: ["ws/.swiftlint.yml": "../.swiftlint.yml"],
            files: ["kit/K.swift"],
            reported: ["ws/Sources/A.swift"]
        ),
    ]
}

// Main-actor for SwiftLintCLIActor's CacheManager, as in ImpactSimulatorConfigEndToEndTests.
@MainActor
struct SimulationWorkspaceRepeatedConfigTests {
    nonisolated private func isSwiftLintAvailable() -> Bool {
        ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint"]
            .contains { FileManager.default.fileExists(atPath: $0) }
    }

    private func write(_ text: String, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Makes `layout` in a folder of its own, which the caller removes.
    private func make(_ layout: RepeatedConfig) throws -> URL {
        let base = PrivateLoop.makeBase(underPrivate: false)
        for file in layout.files + ["ws/Sources/A.swift"] { try write("let a = 1\n", to: base.appending(path: file)) }
        for (folder, text) in layout.configs {
            let config = base.appending(path: folder).appending(path: ".swiftlint.yml")
            try write(text.replacingOccurrences(of: "<base>", with: base.path), to: config)
        }
        for (path, destination) in layout.links {
            let link = base.appending(path: path)
            let folder = link.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
        }
        return base
    }

    @Test("a rule counts where a link leads SwiftLint to the root config from another path, as once it is enabled",
          arguments: RepeatedConfig.all)
    func counted(_ layout: RepeatedConfig) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = try make(layout)
        defer { try? FileManager.default.removeItem(at: base) }
        let cache = base.appending(path: "cache", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let cacheManager = CacheManager(cacheDirectory: cache)
        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)

        let result = try await ImpactSimulator(swiftLintCLI: SwiftLintCLIActor(cacheManager: cacheManager))
            .simulateRule(
                ruleId: "identifier_name",
                workspace: Workspace(path: workspace),
                baseConfigPath: nil,
                options: RuleSimulationOptions(isOptIn: false)
            )

        #expect(result.isMeasured)
        let files = result.affectedFiles.map { file in
            file.hasPrefix("/") ? file.replacingOccurrences(of: base.path + "/", with: "") : "ws/" + file
        }
        #expect(files.sorted() == layout.reported)
    }

    @Test("only a path that leads to the root config counts as it, through however many links")
    func leadsToRootConfig() throws {
        let layout = RepeatedConfig(
            testDescription: "",
            configs: ["base": "line_length: 100\n", "ws/Sources": "line_length: 90\n"],
            links: [
                "ws/.swiftlint.yml": "../base/.swiftlint.yml",
                "kit/Up": "../ws",
                "kit/.swiftlint.yml": "Up/.swiftlint.yml",
                "zoo/.swiftlint.yml": "../base/.swiftlint.yml",
            ],
            reported: []
        )
        let base = try make(layout)
        defer { try? FileManager.default.removeItem(at: base) }
        func leads(_ folder: String) -> Bool {
            WorkspaceMirrorPlan.leads(
                base.appending(path: folder).appending(path: ".swiftlint.yml"),
                to: base.appending(path: "ws/.swiftlint.yml")
            )
        }

        #expect(leads("ws"))
        #expect(leads("kit/Up"))
        #expect(leads("kit"))
        // What the root config, a link, leads to isn't the root config.
        #expect(!leads("base"))
        #expect(!leads("zoo"))
        #expect(!leads("ws/Sources"))
        #expect(!leads("missing"))
    }

    @Test("a parent config that is one file with another in the copy keeps its `excluded`",
          arguments: ["../Kit/.swiftlint.yml", "../kit/Up/.swiftlint.yml"])
    func excludedKept(parent: String) throws {
        // In another case, or through a link the mirror recreates: ../zoo's is the parent config again.
        let base = try make(RepeatedConfig(
            testDescription: "",
            configs: [
                "ws": "included:\n  - Sources\n  - ../kit/K.swift\n  - ../kit/Up/Z.swift\nparent_config: \(parent)\n",
                "kit": "excluded:\n  - <base>/ws/Sources/Gen\n",
                "zoo": "excluded:\n  - <base>/ws/Sources/Gen\n",
            ],
            links: ["kit/Up": "../zoo"],
            files: ["kit/K.swift", "zoo/Z.swift"],
            reported: []
        ))
        defer { try? FileManager.default.removeItem(at: base) }
        let workspace = Workspace(path: base.appending(path: "ws", directoryHint: .isDirectory))
        let mirror = try SimulationWorkspaceBuilder().makeWorkspace(for: workspace, baseConfigPath: nil)
        defer { mirror.cleanup() }
        try mirror.applyRule("identifier_name", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)

        let copy = mirror.root.appending(path: parent)
        #expect(try YAMLConfigurationEngine.loadConfig(at: copy).excluded?.contains { $0.hasPrefix("/") } == false)
    }
}
