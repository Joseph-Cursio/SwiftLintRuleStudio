//
//  SimulatorPrivateExclusionTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  An `excluded` entry in a workspace in `/tmp` or `/var` that is written with the `/private` in front (#204).
//  SwiftLint applies one or not by what it names and which config it is in. Each layout is linted by the real
//  swiftlint binary where it is and in the simulation's copy.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

nonisolated private let isSwiftLintInstalled = [
    "/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint",
].contains { FileManager.default.fileExists(atPath: $0) }

// @MainActor for the reason ImpactSimulatorShadowEndToEndTests gives.
@MainActor
@Suite(.enabled(if: isSwiftLintInstalled))
struct SimulatorPrivateExclusionTests {
    /// The workspace `<base>/top/ws`, with a file in `Sources` and one in `Gen`, and `<base>/kit` beside `top`.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The configs by name, `<base>` standing for the folder's path with `/private`, `<BASE>` for the same with
        /// `/PRIVATE`, and `<plain>` for it without.
        let configs: [String: String]
        /// Where links in the workspace lead, by name.
        var links: [String: String] = [:]
        /// The workspace is opened by its path with `/private`.
        var isOpenedByRealPath = false
        /// The files SwiftLint reports, by their paths from `<base>`.
        let reported: [String]

        /// `root` and a parent config, which makes the root config the second.
        static func belowParent(_ root: String) -> [String: String] {
            [".swiftlint.yml": root + "parent_config: up.yml\n", "up.yml": "opt_in_rules: []\n"]
        }
    }

    nonisolated static let sources = "top/ws/Sources/A.swift"
    nonisolated static let generated = "top/ws/Gen/G.swift"
    nonisolated static let kit = "kit/K.swift"

    nonisolated static let patterns = [
        Layout(
            testDescription: "a pattern matches nothing in the only config",
            configs: [".swiftlint.yml": "excluded: [<base>/top/ws/G*]\n"],
            reported: [generated, sources]
        ),
        Layout(
            testDescription: "a pattern matches below a parent config",
            configs: Layout.belowParent("excluded: [<base>/top/ws/G*]\n"),
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern matches below a parent config that isn't there",
            configs: [".swiftlint.yml": "excluded: [<base>/top/ws/G*]\nparent_config: none.yml\n"],
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern matches in a child config",
            configs: [".swiftlint.yml": "child_config: more.yml\n", "more.yml": "excluded: [<base>/top/ws/G*]\n"],
            reported: [sources]
        ),
        Layout(
            testDescription: "a path that leads somewhere matches",
            configs: [".swiftlint.yml": "excluded: [<base>/top/ws/Gen]\n"],
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern without the prefix matches",
            configs: [".swiftlint.yml": "excluded: [<plain>/top/ws/G*]\n"],
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern over the folder holding the workspace matches nothing in the only config",
            configs: [".swiftlint.yml": "excluded: [<base>/*]\n"],
            reported: [generated, sources]
        ),
    ]

    nonisolated static let spellings = [
        Layout(
            testDescription: "a path with the prefix in another case matches nothing in the only config",
            configs: [".swiftlint.yml": "excluded: [<BASE>/top/ws/Gen]\n"],
            reported: [generated, sources]
        ),
        Layout(
            testDescription: "a path with the prefix in another case matches below a parent config",
            configs: Layout.belowParent("excluded: [<BASE>/top/ws/Gen]\n"),
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern with a folder in another case matches nothing in the only config",
            configs: [".swiftlint.yml": "excluded: [<base>/TOP/ws/G*]\n"],
            reported: [generated, sources]
        ),
        Layout(
            testDescription: "a pattern with a folder in another case matches below a parent config",
            configs: Layout.belowParent("excluded: [<base>/TOP/ws/G*]\n"),
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern from ${PWD} matches",
            configs: [".swiftlint.yml": "excluded: [\"${PWD}/G*\"]\n"],
            reported: [sources]
        ),
        Layout(
            testDescription: "a pattern from ${PWD} matches nothing where that has the prefix",
            configs: [".swiftlint.yml": "excluded: [\"${PWD}/G*\"]\n"],
            isOpenedByRealPath: true,
            reported: [generated, sources]
        ),
    ]

    nonisolated static let beside = [
        Layout(
            testDescription: "a pattern matches nothing in a linked folder in the only config",
            configs: [".swiftlint.yml": "excluded: [<base>/kit/K*]\n"],
            links: ["L": "../../kit"],
            reported: [kit, generated, sources]
        ),
        Layout(
            testDescription: "a pattern matches in a linked folder below a parent config",
            configs: Layout.belowParent("excluded: [<base>/kit/K*]\n"),
            links: ["L": "../../kit"],
            reported: [generated, sources]
        ),
        Layout(
            testDescription: "a pattern doesn't match a linked file, which SwiftLint finds without the prefix",
            configs: Layout.belowParent("excluded: [<base>/kit/K*]\n"),
            links: ["K.swift": "../../kit/K.swift"],
            reported: [kit, generated, sources]
        ),
        Layout(
            testDescription: "a child config's pattern cancels an inclusion that comes to the same path",
            configs: [
                ".swiftlint.yml": "included: [../../kit/*.swift]\nchild_config: more.yml\n",
                "more.yml": "excluded: [<base>/kit/*.swift]\n",
            ],
            reported: [generated, sources]
        ),
        Layout(
            testDescription: "so does a path that leads nowhere",
            configs: [
                ".swiftlint.yml": "included: [../../none]\nchild_config: more.yml\n",
                "more.yml": "excluded: [<base>/none]\n",
            ],
            reported: [generated, sources]
        ),
        Layout(
            testDescription: "with a parent config on top it doesn't, and matches nothing the inclusion finds",
            configs: [
                ".swiftlint.yml": "included: [../../kit/*.swift]\nparent_config: up.yml\nchild_config: more.yml\n",
                "up.yml": "opt_in_rules: []\n",
                "more.yml": "excluded: [<base>/kit/*.swift]\n",
            ],
            reported: [kit]
        ),
        Layout(
            testDescription: "a relative exclusion doesn't cancel an inclusion with the prefix that leads nowhere",
            configs: [
                ".swiftlint.yml": "excluded: [../../none]\nparent_config: up.yml\nchild_config: more.yml\n",
                "up.yml": "opt_in_rules: []\n",
                "more.yml": "included: [<base>/none, Sources]\n",
            ],
            links: ["Sources/K": "../../../kit"],
            reported: [kit, sources]
        ),
        Layout(
            testDescription: "an inclusion doesn't cancel an exclusion from ${PWD} that ends in a slash",
            configs: [
                ".swiftlint.yml": "excluded: [\"${PWD}/Gen/\"]\nparent_config: up.yml\nchild_config: more.yml\n",
                "up.yml": "opt_in_rules: []\n",
                "more.yml": "included: [Gen, Sources]\n",
            ],
            reported: [sources]
        ),
    ]

    @Test("counts as `swiftlint lint` does", arguments: patterns + spellings + beside)
    func counted(layout: Layout) async throws {
        let folder = "PrivateExclusionTests-\(UUID().uuidString)"
        let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: folder)
        defer { try? FileManager.default.removeItem(at: base) }
        try makeFiles(layout, in: base)
        try await expectAgreement(on: layout.reported, in: base, prefix: layout.isOpenedByRealPath ? "/private" : "")
    }

    /// The only config's paths all get `/private` in front, and the home folder isn't there.
    @Test("a pattern in the home folder matches only below a parent config", arguments: [false, true])
    func linkedToHome(isBelowParent: Bool) async throws {
        let folder = "PrivateExclusionTests-\(UUID().uuidString)"
        let base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: folder)
        let home = URL.cachesDirectory.appending(path: folder)
        defer {
            try? FileManager.default.removeItem(at: base)
            try? FileManager.default.removeItem(at: home)
        }
        try write("let a = 1\n", to: home.appending(path: "Gen/H.swift"))
        let excluded = "excluded: [\"\(home.path)/G*\"]\n"
        let configs = isBelowParent ? Layout.belowParent(excluded) : [".swiftlint.yml": excluded]
        try makeFiles(Layout(testDescription: "", configs: configs, links: ["L": home.path], reported: []), in: base)

        let linked = isBelowParent ? [] : [home.appending(path: "Gen/H.swift").path]
        try await expectAgreement(on: linked + [Self.generated, Self.sources], in: base, prefix: "")
    }

    /// A folder right in `/private` has one path, and only root can make one, so SwiftLint doesn't lint this.
    @Test("exclusions in a folder of /private that isn't /tmp, /var or /etc stay as written")
    func elsewhereInPrivate() throws {
        let workspace = URL(fileURLWithPath: "/private/tftpboot", isDirectory: true)
        try #require(MirrorScope.isUnderPrivate(workspace))
        let walk = SwiftLintFileWalk(
            workspace: workspace,
            configs: [.init(file: nil, included: [], excluded: [])],
            isComplete: true
        )
        var builder = MirrorScopeBuilder(root: workspace.resolvingSymlinksInPath(), workingDirectory: workspace)
        builder.merge(as: walk)
        #expect(builder.readings.inPrivate == nil)

        let temporary = FileManager.default.temporaryDirectory
        builder = MirrorScopeBuilder(root: temporary.resolvingSymlinksInPath(), workingDirectory: temporary)
        builder.merge(as: SwiftLintFileWalk(workspace: temporary, configs: walk.configs, isComplete: true))
        #expect(builder.readings.inPrivate != nil)
    }

    // MARK: - Helpers

    /// Has SwiftLint lint `<base>/top/ws`, opened by its path with `prefix` in front, and simulates it.
    private func expectAgreement(on reported: [String], in base: URL, prefix: String) async throws {
        let workspace = URL(fileURLWithPath: prefix + base.path + "/top/ws", isDirectory: true)
        let cache = CacheManager(cacheDirectory: base.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let violations = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = violations.filter { $0["rule_id"] as? String == "identifier_name" }
            .compactMap { $0["file"] as? String }
        #expect(relative(files, to: base) == reported.sorted())

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "identifier_name",
            workspace: Workspace(path: workspace),
            baseConfigPath: nil,
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(relative(Array(result.affectedFiles), to: base) == reported.sorted())
    }

    private func makeFiles(_ layout: Layout, in base: URL) throws {
        for file in [Self.sources, Self.generated, Self.kit] {
            try write("let a = 1\n", to: base.appending(path: file))
        }
        for (name, text) in layout.configs {
            let filled = text.replacingOccurrences(of: "<base>", with: "/private" + base.path)
                .replacingOccurrences(of: "<BASE>", with: "/PRIVATE" + base.path)
                .replacingOccurrences(of: "<plain>", with: base.path)
            try write(filled, to: base.appending(path: "top/ws/" + name))
        }
        for (name, target) in layout.links {
            let link = base.appending(path: "top/ws/" + name)
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: target)
        }
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `files`, each relative to the workspace or absolute, by their paths from `base`, if they are in it.
    private func relative(_ files: [String], to base: URL) -> [String] {
        files.map { file in
            let path = MirrorPaths.unprivate(file.hasPrefix("/") ? file : base.path + "/top/ws/" + file)
            return path.replacingOccurrences(of: base.path + "/", with: "")
        }
        .sorted()
    }
}
