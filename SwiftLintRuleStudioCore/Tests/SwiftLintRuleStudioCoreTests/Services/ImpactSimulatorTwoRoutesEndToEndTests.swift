//
//  ImpactSimulatorTwoRoutesEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Two routes to one file outside the workspace. SwiftLint lints one in `/tmp` or `/var` twice when it gets both its
//  paths, with `/private` and without, and one anywhere else once. The simulation's copy is in `/var` or not as the
//  workspace is, whatever the file is, and must count the file as often all the same (#331). Each layout is linted by
//  the real swiftlint binary where it is and in the simulation's copy.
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
struct ImpactSimulatorTwoRoutesEndToEndTests {
    /// Where the workspace is, and where the folder outside it.
    nonisolated enum Places: Sendable, CaseIterable {
        case workspaceInPrivate, folderInPrivate, bothInPrivate, neitherInPrivate

        var workspace: URL {
            self == .workspaceInPrivate || self == .bothInPrivate ? FileManager.default.temporaryDirectory
                : .cachesDirectory
        }

        var folder: URL {
            self == .folderInPrivate || self == .bothInPrivate ? URL(filePath: "/tmp", directoryHint: .isDirectory)
                : .cachesDirectory
        }
    }

    /// A workspace with a file, and `<far>`, a folder outside it with a file in `kit` and one in `kit/sub`.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let config: String
        /// `more.yml`, for the config that pulls it in.
        var more = ""
        /// By their paths in the folder that holds the workspace, or `<far>` for the other folder.
        var links: [String: String] = [:]
        /// `kit/.swiftlint.yml` in the folder, if there is one.
        var nested: String?
        /// How often SwiftLint finds a violation in `kit/K.swift` when it is in `/tmp`, and when it isn't.
        var foundInPrivate = 2
        var foundElsewhere = 1
        /// Whether SwiftLint lints `kit/sub/S.swift`.
        var hasSubfolder = true
    }

    nonisolated static let layouts = [
        Layout(
            testDescription: "a link to the folder, and one to the file",
            config: "excluded: [none]\n",
            links: ["ws/Linked": "<far>/kit", "ws/File.swift": "<far>/kit/K.swift"]
        ),
        Layout(
            testDescription: "a link to the folder, and an entry in a child config for the file",
            config: "included: [.]\nexcluded: [none]\nchild_config: more.yml\n",
            more: "included: [<far>/kit/K.swift]\n",
            links: ["ws/Linked": "<far>/kit"]
        ),
        Layout(
            testDescription: "two links to the folder",
            config: "excluded: [none]\n",
            links: ["ws/Linked": "<far>/kit", "ws/Other": "<far>/kit"],
            foundInPrivate: 1
        ),
        // The entry with a slash is another path to SwiftLint, wherever the file is.
        Layout(
            testDescription: "a link to the folder, and an entry in a child config for the file, with a slash",
            config: "included: [.]\nexcluded: [none]\nchild_config: more.yml\n",
            more: "included: [<far>/kit/K.swift/]\n",
            links: ["ws/Linked": "<far>/kit"],
            foundElsewhere: 2
        ),
        // By its path with /private, SwiftLint takes the file for one with a nested config, and so finds nothing.
        Layout(
            testDescription: "a link to the folder, and one to the file, with a config there that is a parent",
            config: "excluded: [<far>/kit/sub]\nparent_config: <far>/kit/.swiftlint.yml\n",
            links: ["ws/Linked": "<far>/kit", "ws/File.swift": "<far>/kit/K.swift"],
            nested: "line_length: 500\n",
            foundInPrivate: 1,
            hasSubfolder: false
        ),
        // SwiftLint goes from the folder back to the workspace, so the copy is checked against its walk.
        Layout(
            testDescription: "the folder links back to the one holding the workspace",
            config: "excluded: [none]\nchild_config: more.yml\n",
            more: "included: [<far>/kit]\n",
            links: ["<far>/kit/up": "<base>", "ws/File.swift": "<far>/kit/K.swift"]
        ),
    ]

    @Test("a file two routes lead to counts as often as SwiftLint lints it", arguments: layouts, Places.allCases)
    func countsFilesAsSwiftLintDoes(layout: Layout, places: Places) async throws {
        let name = "TwoRoutesTests-\(UUID().uuidString)"
        let base = places.workspace.resolvingSymlinksInPath().appending(path: name, directoryHint: .isDirectory)
        let far = places.folder.appending(path: name + "-far", directoryHint: .isDirectory)
        let cacheFolder = URL.cachesDirectory.appending(path: name + "-cache", directoryHint: .isDirectory)
        defer { for folder in [base, far, cacheFolder] { try? FileManager.default.removeItem(at: folder) } }
        func filled(_ text: String) -> String {
            text.replacingOccurrences(of: "<far>", with: far.path).replacingOccurrences(of: "<base>", with: base.path)
        }

        let workspace = base.appending(path: "ws", directoryHint: .isDirectory)
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try write(long, to: workspace.appending(path: "A.swift"))
        try write(long, to: far.appending(path: "kit/K.swift"))
        try write(long, to: far.appending(path: "kit/sub/S.swift"))
        try write("line_length: 40\n" + filled(layout.config), to: workspace.appending(path: ".swiftlint.yml"))
        try write(filled(layout.more), to: workspace.appending(path: "more.yml"))
        if let nested = layout.nested { try write(nested, to: far.appending(path: "kit/.swiftlint.yml")) }
        for (link, target) in layout.links {
            let path = link.hasPrefix("<") ? filled(link) : base.path + "/" + link
            try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: filled(target))
        }
        let isInPrivate = places == .folderInPrivate || places == .bothInPrivate
        let expected = ["A.swift"] + (layout.hasSubfolder ? ["S.swift"] : [])
            + Array(repeating: "K.swift", count: isInPrivate ? layout.foundInPrivate : layout.foundElsewhere)
        func names(_ files: [String]) -> [String] { files.map { URL(fileURLWithPath: $0).lastPathComponent }.sorted() }

        let cli = SwiftLintCLIActor(cacheManager: CacheManager(cacheDirectory: cacheFolder))
        let output = try await cli.executeLintCommand(configPath: nil, workspacePath: workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let files = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(names(files) == expected.sorted())

        let result = try await ImpactSimulator(swiftLintCLI: cli).simulateRule(
            ruleId: "line_length",
            workspace: Workspace(path: workspace),
            baseConfigPath: workspace.appending(path: ".swiftlint.yml"),
            options: RuleSimulationOptions(isOptIn: false)
        )
        #expect(result.isMeasured)
        #expect(names(result.violations.map(\.filePath)) == expected.sorted())
        #expect(result.affectedFiles.count == Set(expected).count)
    }

    @Test("of the two paths a copy in /var has, the one without /private stands for the file")
    func plainPathStandsForFile() {
        let folder = WorkspaceMirrorPlan.ExternalFolder(original: URL(filePath: "/Users/me/kit"), path: "outside/0")
        let mapping = MirrorPathMapping(container: URL(filePath: "/var/folders/mirror"), folders: [folder])
        let copy = "/var/folders/mirror/outside/0/K.swift"
        #expect(mapping.originals(of: ["/private" + copy, copy]) == [
            copy: ["/Users/me/kit/K.swift"], "/private" + copy: [],
        ])
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }
}
