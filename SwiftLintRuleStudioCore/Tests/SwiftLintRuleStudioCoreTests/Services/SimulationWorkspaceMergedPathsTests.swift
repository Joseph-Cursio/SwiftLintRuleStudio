//
//  SimulationWorkspaceMergedPathsTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Configs that include and exclude one folder. SwiftLint cancels the two only where it spells both paths
//  the same, and while anything stays excluded it goes through every link, so the mirror needs what lies
//  behind them.
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudioCore
import Testing

/// Configs of a workspace `top/ws`, and what `swiftlint lint` 0.65.1 reports `identifier_name` for with
/// them: beside `top` is `kit`, which holds a link to `far`.
nonisolated struct MergedPaths: Sendable, CustomTestStringConvertible {
    static let both = "included:\n  - Sources\n  - ../../kit\n"
    static let linked = ["far/F.swift", "kit/B.swift"]
    static let unlinked = ["kit/B.swift", "top/ws/Sources/A.swift"]

    let testDescription: String
    /// By their paths from `top`.
    let configs: [String: String]
    let reported: [String]
    /// The same in `/tmp` and `/var`.
    let reportedUnderPrivate: [String]

    static let all: [Self] = [
        Self(
            testDescription: "a parent config excludes a folder the workspace's includes (#202)",
            configs: [
                "base.yml": "excluded:\n  - ws/Sources\n",
                "ws/.swiftlint.yml": both + "parent_config: ../base.yml\n",
            ],
            reported: unlinked,
            reportedUnderPrivate: linked
        ),
        Self(
            testDescription: "the same, `included` with a slash at the end",
            configs: [
                "base.yml": "excluded:\n  - ws/Sources\n",
                "ws/.swiftlint.yml": "included:\n  - Sources/\n  - ../../kit\nparent_config: ../base.yml\n",
            ],
            reported: linked,
            reportedUnderPrivate: linked
        ),
        Self(
            testDescription: "the same, the parent config with a parent of its own",
            configs: [
                "base2.yml": "line_length: 100\n",
                "base.yml": "excluded:\n  - ws/Sources\nparent_config: base2.yml\n",
                "ws/.swiftlint.yml": both + "parent_config: ../base.yml\n",
            ],
            reported: unlinked,
            reportedUnderPrivate: unlinked
        ),
        Self(
            testDescription: "the workspace's config excludes a folder its child config includes",
            configs: [
                "ws/.swiftlint.yml": "excluded:\n  - Sources\nchild_config: child.yml\n",
                "ws/child.yml": both,
            ],
            reported: unlinked,
            reportedUnderPrivate: linked
        ),
        Self(
            testDescription: "the same, with a parent config that isn't there",
            configs: [
                "ws/.swiftlint.yml": "excluded:\n  - Sources\nchild_config: child.yml\nparent_config: nope.yml\n",
                "ws/child.yml": both,
            ],
            reported: unlinked,
            reportedUnderPrivate: unlinked
        ),
    ]
}

@MainActor
struct SimulationWorkspaceMergedPathsTests {
    nonisolated private func isSwiftLintAvailable() -> Bool {
        ["/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/usr/bin/swiftlint"]
            .contains { FileManager.default.fileExists(atPath: $0) }
    }

    @Test("a folder one config includes and another excludes counts as `swiftlint lint` counts it",
          arguments: MergedPaths.all, [false, true])
    func counted(_ layout: MergedPaths, underPrivate: Bool) async throws {
        guard isSwiftLintAvailable() else { return }
        let base = PrivateLoop.makeBase(underPrivate: underPrivate)
        defer { try? FileManager.default.removeItem(at: base) }
        let sources = ["top/ws/Sources/A.swift", "kit/B.swift", "far/F.swift"].map { ($0, "let a = 1\n") }
        for (path, text) in sources + layout.configs.map({ ("top/" + $0.key, $0.value) }) {
            let file = base.appending(path: path)
            let folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        let link = base.appending(path: "kit/L").path
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "../far")
        let cache = base.appending(path: "cache", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)

        let cacheManager = CacheManager(cacheDirectory: cache)
        let result = try await ImpactSimulator(swiftLintCLI: SwiftLintCLIActor(cacheManager: cacheManager))
            .simulateRule(
                ruleId: "identifier_name",
                workspace: Workspace(path: base.appending(path: "top/ws", directoryHint: .isDirectory)),
                baseConfigPath: nil,
                options: RuleSimulationOptions(isOptIn: false)
            )

        #expect(result.isMeasured)
        let files = result.affectedFiles.map { file in
            file.hasPrefix("/") ? file.replacingOccurrences(of: base.path + "/", with: "") : "top/ws/" + file
        }
        #expect(files.sorted() == (underPrivate ? layout.reportedUnderPrivate : layout.reported))
    }
}
