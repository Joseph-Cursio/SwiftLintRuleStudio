//
//  ImpactSimulatorDataVolumeEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  `/System/Volumes/Data` is a second path macOS has for most of the disk, so `included` can name one folder by two
//  paths (#250). Whether SwiftLint lints its files once, twice or not at all depends on `excluded` and on where the
//  workspace is. Each layout is linted by the real swiftlint binary where it is and in the simulation's copy.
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
struct ImpactSimulatorDataVolumeEndToEndTests {
    /// `<base>/top/ws` with a file in it and one in `Gen`, `<base>/kit`, `<base>/link`, which leads to `top`,
    /// `<base>/out` with a link to `<base>/other`, and `<home>/shared` in the caches folder with a link to itself.
    /// `<data>` stands for `/System/Volumes/Data` and the real path of `<base>`.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let config: String
        /// `more.yml`, for the configs that pull it in.
        var more = ""
        /// Files besides, by their paths in `<base>`.
        var files: [String] = []
        let violations: [String]
    }

    nonisolated static let own = ["top/ws/A.swift", "top/ws/Gen/G.swift"]
    nonisolated static let withKit = ["kit/K.swift"] + own
    /// `G.swift` a second time, by the path the config has.
    nonisolated static let twice = ["<data>/top/ws/Gen/G.swift"] + own

    /// What SwiftLint makes of these is the same in `/tmp` and elsewhere.
    nonisolated static let anywhere = [
        Layout(
            testDescription: "a folder of the workspace, once",
            config: "included: [., <data>/top/ws/Gen]\nexcluded: [none]\n",
            violations: own
        ),
        Layout(
            testDescription: "an exclusion takes the folder, though a parent config has it",
            config: "included: [., <data>/top/ws/Gen]\nparent_config: more.yml\n",
            more: "excluded: [Gen]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "a child config's inclusion doesn't cancel the exclusion",
            config: "included: [.]\nexcluded: [Gen]\nchild_config: more.yml\n",
            more: "included: [<data>/top/ws/Gen]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "an exclusion by the same path cancels the inclusion, and matches nothing",
            config: "included: [., <data>/kit]\nchild_config: more.yml\n",
            more: "excluded: [<data>/kit]\n",
            violations: own
        ),
        Layout(
            testDescription: "nor where the first config is one that isn't there",
            config: "included: [A.swift]\nexcluded: [Gen]\nparent_config: nope.yml\nchild_config: more.yml\n",
            more: "included: [<data>/top/ws/Gen]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "a wildcard exclusion that starts further up than the workspace's holder",
            config: "included: [A.swift, Gen]\nexcluded: [\"../../*/ws/Gen\"]\n",
            violations: ["top/ws/A.swift"]
        ),
        Layout(
            testDescription: "a folder beside the workspace, in a child config",
            config: "included: [., ../../kit]\nexcluded: [none]\nchild_config: more.yml\n",
            more: "included: [<data>/kit/]\n",
            violations: withKit
        ),
        Layout(
            testDescription: "a wildcard exclusion that starts four folders up, and matches nothing",
            config: "included: [A.swift, Gen]\nexcluded: [\"../../../../*/none/x\"]\n",
            violations: own
        ),
        Layout(
            testDescription: "a folder two configs disagree on, by a name the exclusion doesn't take",
            config: "included: [A.swift]\nexcluded: [\"G\u{e9}n\"]\nchild_config: more.yml\n",
            more: "included: [\"<data>/top/ws/G\u{e9}n\"]\n",
            files: ["top/ws/G\u{e9}n/E.swift"],
            violations: ["top/ws/A.swift", "top/ws/G\u{e9}n/E.swift"]
        ),
    ]

    nonisolated static let outsidePrivate = patterns + [
        Layout(
            testDescription: "nothing is excluded",
            config: "included: [., <data>/top/ws/Gen]\n",
            violations: twice
        ),
        Layout(
            testDescription: "a file",
            config: "included: [., <data>/top/ws/Gen/G.swift]\nexcluded: [none]\n",
            violations: twice
        ),
        Layout(
            testDescription: "a pattern for files",
            config: "included: [., <data>/top/ws/Gen/*.swift]\nexcluded: [none]\n",
            violations: twice
        ),
        Layout(
            testDescription: "a pattern for folders",
            config: "included: [., \"<data>/top/ws/G*\"]\nexcluded: [none]\n",
            violations: own
        ),
        Layout(
            testDescription: "a folder beside the workspace",
            config: "included: [., <data>/kit]\nexcluded: [none]\n",
            violations: withKit
        ),
    ]

    /// SwiftLint takes a path in the first config that isn't in `/private` for one that is, and finds nothing there.
    nonisolated static let inPrivate = [
        Layout(testDescription: "a folder", config: "included: [., <data>/top/ws/Gen]\n", violations: own),
        Layout(testDescription: "a folder beside it", config: "included: [., <data>/kit]\n", violations: own),
        Layout(
            testDescription: "an exclusion takes the folder, but not where a link in it leads",
            config: "included: [A.swift, <data>/out]\nparent_config: more.yml\n",
            more: "excluded: [../../out]\n",
            violations: ["other/O.swift", "top/ws/A.swift"]
        ),
        Layout(
            testDescription: "a folder with a link that never ends, by its one path",
            config: "included: [., <home>/shared]\nexcluded: [none]\n",
            violations: own
        ),
    ]

    nonisolated static let inChildConfig = Layout(
        testDescription: "a folder a child config includes",
        config: "included: [.]\nchild_config: more.yml\n",
        more: "included: [<data>/top/ws/Gen]\n",
        violations: twice
    )

    @Test("a folder included by its path on the data volume is linted as often as by SwiftLint", arguments: anywhere)
    func countsFilesAsSwiftLintDoes(layout: Layout) async throws {
        try await check(layout, in: FileManager.default.temporaryDirectory)
        try await check(layout, in: .cachesDirectory)
    }

    @Test("so too outside /private, where SwiftLint may lint its files twice", arguments: outsidePrivate)
    func outsidePrivate(layout: Layout) async throws {
        try await check(layout, in: .cachesDirectory)
    }

    @Test("so too in /private, where SwiftLint may find nothing by that path", arguments: inPrivate + [inChildConfig])
    func inPrivate(layout: Layout) async throws {
        try await check(layout, in: FileManager.default.temporaryDirectory)
    }

    @Test("a path SwiftLint finds nothing by isn't too far from the workspace", arguments: inPrivate)
    func deepInPrivate(layout: Layout) async throws {
        try await check(layout, in: FileManager.default.temporaryDirectory, below: "one/two/three/four/five/six")
    }

    /// Has SwiftLint lint `layout` where it is, in a new folder in `holder`, and simulates it.
    private func check(_ layout: Layout, in holder: URL, below folders: String = "") async throws {
        let name = "DataVolumeTests-\(UUID().uuidString)"
        let top = holder.appending(path: name, directoryHint: .isDirectory)
        let home = URL.cachesDirectory.appending(path: name + "-home", directoryHint: .isDirectory)
        defer {
            try? FileManager.default.removeItem(at: top)
            try? FileManager.default.removeItem(at: home)
        }
        let base = folders.isEmpty ? top : top.appending(path: folders, directoryHint: .isDirectory)
        let (workspace, data) = try makeWorkspace(layout, in: base, home: home)
        let cache = CacheManager(cacheDirectory: top.appending(path: "cache", directoryHint: .isDirectory))
        let cli = SwiftLintCLIActor(cacheManager: cache)
        func relative(_ files: [String]) -> [String] {
            files.map { file in
                guard !file.hasPrefix(data) else { return "<data>" + file.dropFirst(data.count) }
                let url = file.hasPrefix("/") ? URL(fileURLWithPath: file) : workspace.appending(path: file)
                return ConfigTreeDiscovery.path(of: url.standardizedFileURL, from: base)
            }
            .sorted()
        }

        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(relative(files) == layout.violations)

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(result.violationCount == layout.violations.count)
        #expect(relative(Array(result.affectedFiles)) == layout.violations)
    }

    /// The workspace, and what `<data>` stands for.
    private func makeWorkspace(_ layout: Layout, in base: URL, home: URL) throws -> (workspace: URL, data: String) {
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try write("", to: base.appending(path: "top/ws/more.yml"))
        for file in layout.files {
            // `FileManager` would store an accent as a letter and a mark.
            mkdir(base.path + "/" + file.split(separator: "/").dropLast().joined(separator: "/"), 0o755)
        }
        for source in Self.withKit + ["other/O.swift", "out/U.swift"] + layout.files {
            try write(long, to: base.appending(path: source))
        }
        let shared = home.appending(path: "shared", directoryHint: .isDirectory)
        try write(long, to: shared.appending(path: "S.swift"))
        try FileManager.default.createSymbolicLink(
            atPath: shared.appending(path: "back").path,
            withDestinationPath: "../shared"
        )
        try FileManager.default.createSymbolicLink(
            atPath: base.appending(path: "link").path,
            withDestinationPath: "top"
        )
        try FileManager.default.createSymbolicLink(
            atPath: base.appending(path: "out/in").path,
            withDestinationPath: "../other"
        )
        let data = "/System/Volumes/Data" + (try #require(StoredSpelling.realPath(of: base)))
        let workspace = base.appending(path: "top/ws", directoryHint: .isDirectory)
        for (name, text) in [(".swiftlint.yml", "line_length: 40\n" + layout.config), ("more.yml", layout.more)] {
            let filled = text.replacingOccurrences(of: "<data>", with: data)
                .replacingOccurrences(of: "<home>", with: home.path)
            try write(filled, to: workspace.appending(path: name))
        }
        return (workspace, data)
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }
}
