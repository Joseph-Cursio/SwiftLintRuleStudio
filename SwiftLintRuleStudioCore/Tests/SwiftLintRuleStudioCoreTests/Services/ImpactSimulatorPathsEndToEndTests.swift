//
//  ImpactSimulatorPathsEndToEndTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What SwiftLint decides by a file's path: whether a config the root one pulls in is a folder's own too, and what a
//  baseline covers. It has two paths for a file in `/tmp` or `/var`, and a copy of the workspace has others, but the
//  simulation must count the same, or stop (#335). Each layout is linted by the real swiftlint binary where it is and
//  in the simulation's copy.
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
struct ImpactSimulatorPathsEndToEndTests {
    typealias Places = ImpactSimulatorTwoRoutesEndToEndTests.Places

    /// A workspace with `A.swift` and a link `Linked` to `<far>/kit`, a folder outside it with `K.swift` and
    /// `sub/S.swift`. Each breaks `line_length` with a limit of 40, and not of 500.
    nonisolated struct Layout: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let config: String
        /// `.swiftlint.yml` in `<far>/kit`, and in `<far>`.
        var inFolder: String?
        var aboveFolder: String?
        /// The path in `baseline.json` for the violation in `kit/K.swift`.
        var baselineKey: String?
        /// Whether the workspace has a link to `K.swift` as well.
        var hasFileLink = false
        /// Where SwiftLint finds violations when the folder is in `/tmp`, and when it isn't.
        let inPrivate: [String]
        let elsewhere: [String]
        /// Where the simulation can't count them.
        var stops: Places?
    }

    nonisolated static let parent = "excluded: [none]\nparent_config: <far>/kit/.swiftlint.yml\n"

    nonisolated static let layouts = [
        Layout(
            testDescription: "a parent config in the folder, stricter",
            config: parent + "line_length: 500\n",
            inFolder: "line_length: 40\n",
            inPrivate: ["K.swift", "S.swift"],
            elsewhere: []
        ),
        Layout(
            testDescription: "a parent config in the folder, laxer",
            config: parent + "line_length: 40\n",
            inFolder: "line_length: 500\n",
            inPrivate: ["A.swift"],
            elsewhere: ["A.swift", "K.swift", "S.swift"]
        ),
        Layout(
            testDescription: "a parent config above the folder",
            config: "excluded: [none]\nparent_config: <far>/.swiftlint.yml\nline_length: 500\n",
            aboveFolder: "line_length: 40\n",
            inPrivate: ["K.swift", "S.swift"],
            elsewhere: []
        ),
        Layout(
            testDescription: "a parent config that names paths and a parent of its own",
            config: parent + "line_length: 500\n",
            inFolder: "excluded: [sub]\nparent_config: ../.swiftlint.yml\nline_length: 40\n",
            aboveFolder: "line_length: 500\n",
            inPrivate: ["K.swift"],
            elsewhere: []
        ),
        Layout(
            testDescription: "a parent config that turns the rule off",
            config: parent + "opt_in_rules: [line_length]\nline_length: 40\n",
            inFolder: "disabled_rules: [line_length]\n",
            inPrivate: ["A.swift"],
            elsewhere: ["A.swift", "K.swift", "S.swift"]
        ),
        Layout(
            testDescription: "a child config in the folder",
            config: "excluded: [none]\nchild_config: <far>/kit/.swiftlint.yml\nline_length: 500\n",
            inFolder: "line_length: 40\n",
            inPrivate: ["A.swift", "K.swift", "S.swift"],
            elsewhere: ["A.swift", "K.swift", "S.swift"]
        ),
        // SwiftLint finds the config through the link, by a path it doesn't know it by, wherever the folder is.
        Layout(
            testDescription: "a parent config in a folder `included` names by a link",
            config: "included: [A.swift, Linked]\nparent_config: <far>/kit/.swiftlint.yml\nline_length: 500\n",
            inFolder: "line_length: 40\n",
            inPrivate: ["K.swift", "S.swift"],
            elsewhere: ["K.swift", "S.swift"]
        ),
        Layout(
            testDescription: "a parent config named by a link, that turns the rule off",
            config: "excluded: [none]\nparent_config: Linked/.swiftlint.yml\nopt_in_rules: [line_length]\n"
                + "line_length: 40\n",
            inFolder: "disabled_rules: [line_length]\n",
            inPrivate: ["A.swift"],
            elsewhere: ["A.swift"]
        ),
        // SwiftLint applies the config again to a file by one of its paths, and not by the other.
        Layout(
            testDescription: "a parent config in the folder, and a file with two paths",
            config: parent + "line_length: 500\n",
            inFolder: "line_length: 40\n",
            hasFileLink: true,
            inPrivate: ["K.swift", "S.swift"],
            elsewhere: [],
            stops: .folderInPrivate
        ),
        Layout(
            testDescription: "a baseline with the path without /private",
            config: "excluded: [none]\nbaseline: baseline.json\nline_length: 40\n",
            baselineKey: "<far>/kit/K.swift",
            inPrivate: ["A.swift", "K.swift", "S.swift"],
            elsewhere: ["A.swift", "S.swift"]
        ),
        Layout(
            testDescription: "a baseline with the path with /private",
            config: "excluded: [none]\nbaseline: baseline.json\nline_length: 40\n",
            baselineKey: "/private<far>/kit/K.swift",
            inPrivate: ["A.swift", "S.swift"],
            elsewhere: ["A.swift", "K.swift", "S.swift"]
        ),
        Layout(
            testDescription: "a baseline with one of a file's two paths",
            config: "excluded: [none]\nbaseline: baseline.json\nline_length: 40\n",
            baselineKey: "<far>/kit/K.swift",
            hasFileLink: true,
            inPrivate: ["A.swift", "K.swift", "S.swift"],
            elsewhere: ["A.swift", "S.swift"],
            stops: .folderInPrivate
        ),
        // Which files SwiftLint lints, and by which paths, can't be told with a variable that isn't set.
        Layout(
            testDescription: "a file with two paths, and a variable that isn't set",
            config: "excluded: ['${AUDIT_PATHS_TESTS_UNSET}/none']\nline_length: 40\n",
            hasFileLink: true,
            inPrivate: ["A.swift", "K.swift", "K.swift", "S.swift"],
            elsewhere: ["A.swift", "K.swift", "S.swift"],
            stops: .folderInPrivate
        ),
    ]

    @Test("what a file's path decides counts as it does for SwiftLint", arguments: layouts, Places.allCases)
    func countsAsSwiftLintDoes(layout: Layout, places: Places) async throws {
        let folders = try AuditedFolders(places)
        defer { folders.remove() }
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try folders.write([
            "ws/A.swift": long, "<far>/kit/K.swift": long, "<far>/kit/sub/S.swift": long,
            "ws/.swiftlint.yml": layout.config,
            "<far>/kit/.swiftlint.yml": layout.inFolder, "<far>/.swiftlint.yml": layout.aboveFolder,
            "ws/baseline.json": layout.baselineKey.map(Self.baseline),
        ])
        try folders.link("ws/Linked", to: "<far>/kit")
        if layout.hasFileLink { try folders.link("ws/File.swift", to: "<far>/kit/K.swift") }

        let isInPrivate = places == .folderInPrivate || places == .bothInPrivate
        let expected = isInPrivate ? layout.inPrivate : layout.elsewhere
        let output = try await folders.cli.executeLintCommand(configPath: nil, workspacePath: folders.workspace)
        let reported = try #require(try JSONSerialization.jsonObject(with: output) as? [[String: Any]])
        let found = reported.filter { $0["rule_id"] as? String == "line_length" }.compactMap { $0["file"] as? String }
        #expect(folders.names(found) == expected)

        guard layout.stops != places else {
            await #expect(throws: MirrorUnsupportedSetupError.self) { try await folders.simulate("line_length") }
            return
        }
        #expect(try await folders.simulate("line_length") == expected)
    }

    /// SwiftLint applies the parent config again only to the files that `included` names by the folder's own path. Its
    /// copy would be for all files below the folder, or for none.
    @Test("a parent config that applies again to some files stops only the rules it turns off")
    func countsRulesTheParentLeavesOn() async throws {
        let folders = try AuditedFolders(.neitherInPrivate)
        defer { folders.remove() }
        let long = "let text = \"" + String(repeating: "x", count: 50) + "\"\n"
        try folders.write([
            "ws/A.swift": long, "<far>/kit/K.swift": long, "<far>/kit/sub/S.swift": long,
            "ws/.swiftlint.yml": "included: [., Linked/K.swift, <far>/kit/sub]\n"
                + "parent_config: <far>/kit/.swiftlint.yml\nline_length: 40\n",
            "<far>/kit/.swiftlint.yml": "disabled_rules: [colon]\n",
        ])
        try folders.link("ws/Linked", to: "<far>/kit")

        #expect(try await folders.simulate("line_length") == ["A.swift", "K.swift", "S.swift"])
        await #expect(throws: MirrorUnsupportedSetupError.self) { try await folders.simulate("colon") }
    }

    nonisolated private static func baseline(coveringFileAt path: String) -> String {
        """
        [{"text": "", "violation": {"ruleIdentifier": "line_length", "ruleDescription": "", "ruleName": "Line Length",
        "severity": "warning", "location": {"file": "\(path.dropFirst(path.hasPrefix("<") ? 0 : 1))", "line": 1,
        "character": 1}, "reason": "Line should be 40 characters or less; currently it has 63 characters"}}]
        """
    }
}
