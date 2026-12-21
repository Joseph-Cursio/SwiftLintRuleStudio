import Foundation
import SwiftLintInProcessBackend
import SwiftLintRuleStudioCore
import Testing

/// Layouts with a symlink loop that SwiftLint gets out of for a reason the configuration alone
/// doesn't show, so that Core retraces SwiftLint's walk to tell; and some with a symlink to a folder
/// holding the workspace, which SwiftLint comes back to the workspace through.
struct RetracedLoop: Sendable, CustomTestStringConvertible {
    let testDescription: String
    var workspace = "ws"
    let config: String
    /// Besides `Sources/A.swift` in the workspace, by path from the base folder.
    var files: [String] = []
    /// Links by path from the base folder, and where they point.
    let links: [String: String]
    /// In the temporary folder, which is under `/private`, or in the user's caches, which aren't.
    var underPrivate = true
    /// The files SwiftLint lints, by path from the base folder.
    let linted: [String]

    static let all: [Self] = [
        Self(
            testDescription: "excluded folder under one with an accented name",
            workspace: "Développement/ws",
            config: "excluded:\n  - Vendor\n",
            files: ["Développement/ws/Vendor/Vendored.swift"],
            links: ["Développement/ws/Vendor/loop": ".."],
            underPrivate: false,
            linted: ["Développement/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded folder with an emoji in its name",
            config: "excluded:\n  - G😀\n",
            files: ["ws/G😀/G.swift"],
            links: ["ws/G😀/loop": ".."],
            linted: ["ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded folder in another case",
            config: "excluded:\n  - vendor\n",
            files: ["ws/Vendor/V.swift"],
            links: ["ws/Vendor/loop": ".."],
            linted: ["ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded link in another case",
            config: "excluded:\n  - Sources/LOOP\n",
            links: ["ws/Sources/loop": ".."],
            underPrivate: false,
            linted: ["ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded folder an `included` walk starts from",
            config: "included:\n  - Sources\nexcluded:\n  - Sources\n",
            files: ["ws/Other/O.swift"],
            links: ["ws/Sources/loop": ".."],
            linted: ["ws/Other/O.swift"]
        ),
        Self(
            testDescription: "`included` folder through a link to a folder holding the workspace",
            config: "included:\n  - ../kit/Up/ws/Sources\n  - Sources\nexcluded:\n  - Sources/Gen\n",
            files: ["kit/K.swift", "ws/Sources/Gen/G.swift"],
            links: ["kit/Up": ".."],
            linted: ["ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "`included` folder further out through a link to a folder holding the workspace",
            workspace: "top/ws",
            config: "included:\n  - ../up/shared\n  - Sources\nexcluded:\n  - Nope\n",
            files: ["shared/S.swift"],
            links: ["top/up": ".."],
            underPrivate: false,
            linted: ["shared/S.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "folder holding the workspace, linked to from an `included` one",
            workspace: "top/ws",
            config: "included:\n  - ../../kit\n  - .\nexcluded:\n  - Gen\n",
            files: ["kit/K.swift", "top/Package.swift", "top/ws/Gen/G.swift"],
            links: ["kit/up": "../top"],
            linted: ["kit/K.swift", "top/Package.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "accented folder holding the workspace, linked to from an `included` one",
            workspace: "tóp/ws",
            config: "included:\n  - ../../kit\n  - .\nexcluded:\n  - Gen\n",
            files: ["kit/K.swift", "tóp/ws/Gen/G.swift"],
            links: ["kit/up": "../tóp"],
            underPrivate: false,
            linted: ["kit/K.swift", "tóp/ws/Sources/A.swift"]
        ),
    ]
}

/// Core retraces the walk with its own copy of SwiftLint's file walk and matching. These hold it to
/// SwiftLint's own: a simulation counts the same files as linting the workspace does.
@MainActor
@Suite(.serialized)
struct RetracedLoopAgreementTests {
    @Test("a simulation lints what SwiftLint does where a symlink leads back to the workspace",
          arguments: RetracedLoop.all)
    func simulationAgreesWithLint(_ loop: RetracedLoop) async throws {
        let base = try realPath(of: loop.underPrivate ? .temporaryDirectory : .cachesDirectory)
            .appending(path: "RetracedLoopAgreementTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appending(path: loop.workspace, directoryHint: .isDirectory)
        try write(loop.config, to: root.appending(path: ".swiftlint.yml"))
        for file in loop.files + [loop.workspace + "/Sources/A.swift"] {
            try write(SymlinkScenario.source, to: base.appending(path: file))
        }
        for (path, destination) in loop.links {
            let link = base.appending(path: path)
            try FileManager.default.createDirectory(
                at: link.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
        }
        let expected = loop.linted.map { realFile(base.path + "/" + $0, in: root) }.sorted()

        let data = try await SwiftLintInProcessActor().executeLintCommand(configPath: nil, workspacePath: root)
        let report = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let linted = report
            .filter { $0["rule_id"] as? String == "force_cast" }
            .compactMap { $0["file"] as? String }
            .map { realFile($0, in: root) }
        #expect(linted.sorted() == expected, "SwiftLint on the real workspace")

        let workspace = Workspace(path: root)
        let simulated = try await ImpactSimulator(swiftLintCLI: SwiftLintInProcessActor()).simulateRule(
            ruleId: "force_cast",
            workspace: workspace,
            baseConfigPath: workspace.configPath,
            options: RuleSimulationOptions()
        )
        #expect(simulated.measurement == .measured)
        #expect(simulated.violations.map { realFile($0.filePath, in: root) }.sorted() == expected)
    }

    /// `folder` by its real path, under `/private` for one in `/tmp` or `/var`, as an open panel gives
    /// it to the app and `swiftlint lint` run there has it. SwiftLint matches exclusions by it.
    private func realPath(of folder: URL) throws -> URL {
        let real = try #require(realpath(folder.path, nil))
        defer { free(real) }
        return URL(fileURLWithPath: String(cString: real), isDirectory: true)
    }

    private func write(_ content: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    /// `path` as the real file it names, its accents composed.
    private func realFile(_ path: String, in workspace: URL) -> String {
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : workspace.appending(path: path)
        return url.resolvingSymlinksInPath().path.precomposedStringWithCanonicalMapping
    }
}
