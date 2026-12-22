//
//  SimulationWorkspaceLinkedHolderTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  A mirror where a link leads to a folder that holds the workspace: the workspace is in it once,
//  so SwiftLint counts its files once and leaves out what `excluded` names.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

/// A workspace beside or below a folder with a link to one holding it, and what `swiftlint lint`
/// 0.65.1 lints there.
nonisolated struct LinkedHolder: Sendable, CustomTestStringConvertible {
    let testDescription: String
    var workspace = "top/ws"
    let config: String
    /// Besides `Sources/A.swift` and `Gen/G.swift` in the workspace, and `kit/K.swift`.
    var files: [String] = []
    var links = ["kit/up": "../top"]
    let linted: [String]

    /// Every file, by its path from the base folder.
    var allFiles: [String] {
        files + [workspace + "/Sources/A.swift", workspace + "/Gen/G.swift", "kit/K.swift"]
    }

    static let all: [Self] = [
        Self(
            testDescription: "reached from a folder beside it",
            config: "included:\n  - ../../kit\nexcluded:\n  - Gen\n",
            linted: ["kit/K.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "the workspace included too",
            config: "included:\n  - ../../kit\n  - .\nexcluded:\n  - Gen\n",
            linted: ["kit/K.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "more in the folder",
            config: "included:\n  - ../../kit\n  - Sources\nexcluded:\n  - Gen\n  - ../Side/Gen\n",
            files: ["top/Package.swift", "top/Side/S.swift", "top/Side/Gen/G.swift"],
            linted: ["kit/K.swift", "top/Package.swift", "top/Side/S.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "two folders holding it, one in the other",
            workspace: "top/mid/ws",
            config: "included:\n  - ../../../kit\nexcluded:\n  - Gen\n",
            files: ["top/mid/M.swift", "top/T.swift"],
            links: ["kit/up": "../top/mid", "kit/further": "../top"],
            linted: ["kit/K.swift", "top/T.swift", "top/mid/M.swift", "top/mid/ws/Sources/A.swift"]
        ),
        // SwiftLint reads these paths short, so it can't always be told which files it would lint.
        Self(
            testDescription: "an accent in the folder's name",
            workspace: "tóp/ws",
            config: "included:\n  - ../../kit\n  - .\nexcluded:\n  - Gen\n",
            links: ["kit/up": "../tóp"],
            linted: ["kit/K.swift", "tóp/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "an emoji in the workspace's name",
            workspace: "top/w😀s",
            config: "included:\n  - ../../kit\n  - .\nexcluded:\n  - Gen\n",
            linted: ["kit/K.swift", "top/w😀s/Sources/A.swift"]
        ),
        Self(
            testDescription: "nothing excluded, on the way a pattern matches",
            config: "included:\n  - ../../kit/*/ws/Sources\n",
            linted: ["kit/up/ws/Sources/A.swift"]
        ),
    ]

    /// Workspaces with a link to a file in a folder holding them.
    static let linkedFiles: [Self] = [
        Self(
            testDescription: "excluded",
            config: "included:\n  - Sources\nexcluded:\n  - ../P.swift\n",
            files: ["top/P.swift"],
            links: ["top/ws/Sources/L.swift": "../../P.swift"],
            linted: ["top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded, in a folder further up than the one right above",
            workspace: "top/mid/ws",
            config: "included:\n  - Sources\n  - ../../Side\nexcluded:\n  - ../P.swift\n  - ../../P.swift\n",
            files: ["top/P.swift", "top/mid/P.swift", "top/mid/Q.swift", "top/Side/S.swift"],
            links: [
                "top/mid/ws/Sources/L.swift": "../../P.swift",
                "top/mid/ws/Sources/M.swift": "../../../P.swift",
                "top/mid/ws/Sources/N.swift": "../../Q.swift",
            ],
            linted: ["top/Side/S.swift", "top/mid/Q.swift", "top/mid/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "excluded, beside one `included` names",
            config: "included:\n  - Sources\n  - ../Q.swift\nexcluded:\n  - ../P.swift\n",
            files: ["top/P.swift", "top/Q.swift"],
            links: ["top/ws/Sources/L.swift": "../../P.swift"],
            linted: ["top/Q.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "a pattern for files in the folders beside it",
            config: "included:\n  - Sources\nexcluded:\n  - ../*/P.swift\n",
            files: ["top/P.swift"],
            links: ["top/ws/Sources/L.swift": "../../P.swift"],
            linted: ["top/P.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "a pattern for what is hidden beside it",
            config: "included:\n  - Sources\nexcluded:\n  - ../.*\n",
            files: ["top/P.swift"],
            links: ["top/ws/Sources/L.swift": "../../P.swift"],
            linted: ["top/P.swift", "top/ws/Sources/A.swift"]
        ),
        Self(
            testDescription: "another link to a file further out",
            config: "included:\n  - Sources\nexcluded:\n  - Nope\n",
            files: ["top/P.swift", "zoo/F.swift"],
            links: ["top/ws/Sources/L.swift": "../../P.swift", "top/ws/Sources/M.swift": "../../../zoo/F.swift"],
            linted: ["top/P.swift", "top/ws/Sources/A.swift", "zoo/F.swift"]
        ),
        Self(
            testDescription: "one `included` names, and a link to a file further out",
            config: "included:\n  - Sources\n  - ../P.swift\nexcluded:\n  - Nope\n",
            files: ["top/P.swift", "zoo/F.swift"],
            links: ["top/ws/Sources/M.swift": "../../../zoo/F.swift"],
            linted: ["top/P.swift", "top/ws/Sources/A.swift", "zoo/F.swift"]
        ),
        Self(
            testDescription: "in a folder further out, excluded, with another link to one in the folder holding that",
            config: "included:\n  - Sources\nexcluded:\n  - ../../zoo/F.swift\n",
            files: ["E.swift", "zoo/F.swift"],
            links: ["top/ws/Sources/L.swift": "../../../E.swift", "top/ws/Sources/M.swift": "../../../zoo/F.swift"],
            linted: ["E.swift", "top/ws/Sources/A.swift"]
        ),
    ]
}

struct SimulationWorkspaceLinkedHolderTests {
    private func write(_ text: String, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Makes `holder`'s folders, with `configs` too, and mirrors its workspace; then removes both.
    private func withMirror(
        of holder: LinkedHolder,
        configs: [String: String] = [:],
        underPrivate: Bool = false,
        outsideEntryLimit: Int = MirrorLinkDiscovery.outsideEntryLimit,
        _ check: (_ base: URL, _ workspace: URL, _ mirror: SimulationWorkspace) throws -> Void
    ) throws {
        let base = PrivateLoop.makeBase(underPrivate: underPrivate)
        defer { try? FileManager.default.removeItem(at: base) }
        for file in holder.allFiles { try write("let one = 1\n", to: base.appending(path: file)) }
        let workspace = base.appending(path: holder.workspace, directoryHint: .isDirectory)
        try write(holder.config, to: workspace.appending(path: ".swiftlint.yml"))
        for (path, text) in configs { try write(text, to: base.appending(path: path)) }
        for (path, destination) in holder.links {
            let link = base.appending(path: path)
            try FileManager.default.createDirectory(
                at: link.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
        }
        let mirror = try SimulationWorkspaceBuilder(outsideEntryLimit: outsideEntryLimit)
            .makeWorkspace(for: Workspace(path: workspace), baseConfigPath: nil)
        defer { mirror.cleanup() }
        try check(base, workspace, mirror)
    }

    /// The files SwiftLint lints in the workspace, or a mirror of one, at `root`.
    private func linted(at root: URL) throws -> [String] {
        let scope = try MirrorScope.make(workspaceRoot: root, rootConfig: root.appending(path: ".swiftlint.yml"))
        guard case .finds(let found) = try scope.walk.run() else {
            Issue.record("SwiftLint's walk of \(root.path) can't be told")
            return []
        }
        return found.files
    }

    /// The real files in `folder`, however deep, through no link.
    private func swiftFiles(in folder: URL) -> [String] {
        var files: [String] = []
        let listed = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        while let url = listed?.nextObject() as? URL {
            let isFile = try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile
            if url.pathExtension == "swift", isFile == true { files.append(url.path) }
        }
        return files
    }

    private func relative(_ paths: [String], to base: URL) -> [String] {
        let prefix = SwiftLintFileWalk.key(base.resolvingSymlinksInPath().path) + "/"
        let keys = paths.map(SwiftLintFileWalk.key)
        return keys.map { $0.hasPrefix(prefix) ? String($0.dropFirst(prefix.count)) : $0 }.sorted()
    }

    @Test("a folder holding the workspace that a link leads to is mirrored around it, once",
          arguments: LinkedHolder.all, [false, true])
    func mirroredOnce(_ holder: LinkedHolder, underPrivate: Bool) throws {
        try withMirror(of: holder, underPrivate: underPrivate) { base, workspace, mirror in
            try mirror.writeRootConfiguration()
            let container = holder.workspace.split(separator: "/").reduce(mirror.root) { folder, _ in
                folder.deletingLastPathComponent()
            }
            let copies = swiftFiles(in: container).map { mirror.originalPath(ofLinted: $0) ?? $0 }
            #expect(relative(copies, to: base) == holder.allFiles.sorted())

            #expect(try relative(linted(at: workspace), to: base) == holder.linted.sorted())
            let inMirror = try linted(at: mirror.root).map { mirror.originalPath(ofLinted: $0) ?? $0 }
            #expect(relative(inMirror, to: base) == holder.linted.sorted())
        }
    }

    @Test("the configs in and above a folder holding the workspace are mirrored at their places, once")
    func configsInPlace() throws {
        let configs = [".swiftlint.yml", "kit/.swiftlint.yml", "top/.swiftlint.yml", "top/ws/Gen/.swiftlint.yml"]
        try withMirror(
            of: LinkedHolder.all[0],
            configs: Dictionary(uniqueKeysWithValues: configs.map { ($0, "line_length: 100\n") })
        ) { _, _, mirror in
            #expect(mirror.configs.map(\.relativePath).sorted() == [
                "../../.swiftlint.yml",
                "../../kit/.swiftlint.yml",
                "../.swiftlint.yml",
                ".swiftlint.yml",
                "Gen/.swiftlint.yml",
            ])
        }
    }

    @Test("the workspace in a folder holding it doesn't count toward the limit on what is copied from outside")
    func workspaceIsNotCounted() throws {
        // Outside: K.swift and up in kit, ws in top. In the workspace: two folders, a config and two files.
        try withMirror(of: LinkedHolder.all[0], outsideEntryLimit: 3) { _, _, mirror in
            #expect(FileManager.default.fileExists(atPath: mirror.root.appending(path: "Sources/A.swift").path))
        }
        #expect(throws: MirrorTooLargeError.self) {
            try withMirror(of: LinkedHolder.all[0], outsideEntryLimit: 2) { _, _, _ in }
        }
    }

    @Test("a folder holding the workspace SwiftLint only passes through isn't copied whole")
    func passedThrough() throws {
        let holder = LinkedHolder(
            testDescription: "",
            config: "included:\n  - up/Side\nexcluded:\n  - Gen\n",
            files: ["top/Side/S.swift"] + (1...9).map { "top/Other/O\($0).swift" },
            links: ["top/ws/up": ".."],
            linted: ["top/Side/S.swift"]
        )
        try withMirror(of: holder, outsideEntryLimit: 5) { base, _, mirror in
            try mirror.writeRootConfiguration()
            let inMirror = try linted(at: mirror.root).map { mirror.originalPath(ofLinted: $0) ?? $0 }
            #expect(relative(inMirror, to: base) == holder.linted)
        }
    }

    /// Checks that SwiftLint lints the same files, at their real paths, in `mirror` as in the workspace.
    private func expectSameFiles(in mirror: SimulationWorkspace, as workspace: URL, base: URL) throws {
        try mirror.writeRootConfiguration()
        let inMirror = try linted(at: mirror.root).map { mirror.originalPath(ofLinted: $0) ?? $0 }
        #expect(try relative(inMirror, to: base) == relative(linted(at: workspace), to: base))
    }

    @Test("a file a link leads to in a folder holding the workspace is excluded as in the workspace",
          arguments: LinkedHolder.linkedFiles, [false, true])
    func linkedFile(_ holder: LinkedHolder, underPrivate: Bool) throws {
        try withMirror(of: holder, underPrivate: underPrivate) { base, workspace, mirror in
            // Under /private SwiftLint doesn't match where a link leads against `excluded`.
            if !underPrivate {
                #expect(try relative(linted(at: workspace), to: base) == holder.linted.sorted())
            }
            try expectSameFiles(in: mirror, as: workspace, base: base)
        }
    }

    private static let twoLinkedFiles = LinkedHolder.linkedFiles[5]

    /// `top/.swiftlint.yml` applies to P.swift, so it is at the top of the mirror; F.swift has none above it,
    /// and an empty one above its copy keeps SwiftLint from that one.
    @Test("a linked file with no config above it doesn't get another's, which keeps its own place",
          arguments: ["Nope", "../P.swift"])
    func linkedFileWithoutConfig(excluded: String) throws {
        let holder = LinkedHolder(
            testDescription: "",
            config: "included:\n  - Sources\nexcluded:\n  - \(excluded)\n",
            files: Self.twoLinkedFiles.files,
            links: Self.twoLinkedFiles.links,
            linted: []
        )
        try withMirror(of: holder, configs: ["top/.swiftlint.yml": "line_length: 100\n"]) { base, workspace, mirror in
            let empty = "../.swiftlint-rule-studio-outside/0/.swiftlint.yml"
            #expect(mirror.configs.map(\.relativePath).sorted() == [empty, "../.swiftlint.yml", ".swiftlint.yml"])
            try mirror.applyRule("todo", isOptIn: false, isAnalyzer: false, parameterOverrides: nil)
            let written = try String(contentsOf: mirror.root.appending(path: empty), encoding: .utf8)
            #expect(written.trimmingCharacters(in: .whitespacesAndNewlines) == "{}")
            try expectSameFiles(in: mirror, as: workspace, base: base)
        }
    }

    /// The configuration pulls in `top/.swiftlint.yml`, so SwiftLint looking up from P.swift passes over it to
    /// the one above. At its own place P.swift needs both at the top of the mirror.
    private static let parent = "parent_config: ../.swiftlint.yml\n"
    private static let configsAbove = [
        "top/.swiftlint.yml": "line_length: 100\n", ".swiftlint.yml": "line_length: 110\n",
    ]

    @Test("a linked file whose own place would need two configs in one goes apart from it, beside the nearest")
    func linkedFileApart() throws {
        let holder = LinkedHolder(
            testDescription: "",
            config: Self.twoLinkedFiles.config + Self.parent,
            files: Self.twoLinkedFiles.files,
            links: Self.twoLinkedFiles.links,
            linted: []
        )
        try withMirror(of: holder, configs: Self.configsAbove) { base, workspace, mirror in
            #expect(mirror.configs.map { $0.relativePath.split(separator: "/").count }.sorted() == [1, 2, 5, 5])
            try expectSameFiles(in: mirror, as: workspace, base: base)
        }
    }

    @Test("it goes apart too where SwiftLint's walk can't be told, by configs the app can't read as it does",
          arguments: ["excluded:\n  - Gen\n  - ${UNSET}/x\n", "included:\n  - 2024\nexcluded:\n  - Gen\n"])
    func linkedFileApartUntold(_ config: String) throws {
        let holder = LinkedHolder(
            testDescription: "",
            config: config + Self.parent,
            files: Self.twoLinkedFiles.files,
            links: Self.twoLinkedFiles.links,
            linted: []
        )
        try withMirror(of: holder, configs: Self.configsAbove) { base, _, mirror in
            #expect(mirror.configs.count == 4)
            let container = mirror.root.deletingLastPathComponent()
            let copies = swiftFiles(in: container).map { mirror.originalPath(ofLinted: $0) ?? $0 }
            #expect(relative(copies, to: base) == holder.allFiles.filter { $0 != "kit/K.swift" }.sorted())
        }
    }

    @Test("one further up than the mirror stands for stays apart, though excluded, where the walk can't be told")
    func linkedFileFurtherUpUntold() throws {
        let holder = LinkedHolder(
            testDescription: "",
            workspace: "top/mid/ws",
            config: "excluded:\n  - ../../P.swift\n  - ${UNSET}/x\n" + Self.parent,
            files: ["top/P.swift", "top/mid/R.swift", "zoo/F.swift"],
            links: [
                "top/mid/ws/Sources/L.swift": "../../../P.swift",
                "top/mid/ws/Sources/M.swift": "../../R.swift",
                "top/mid/ws/Sources/N.swift": "../../../../zoo/F.swift",
            ],
            linted: []
        )
        let configs = ["top/mid/.swiftlint.yml": "line_length: 100\n", "top/.swiftlint.yml": "line_length: 110\n"]
        try withMirror(of: holder, configs: configs) { base, _, mirror in
            try mirror.writeRootConfiguration()
            // The entry names the copy, wherever that is.
            let config = try YAMLConfigurationEngine.loadConfig(at: mirror.root.appending(path: ".swiftlint.yml"))
            let excluded = try #require(config.excluded?.first)
            let copy = mirror.root.appending(path: excluded).standardizedFileURL
            #expect(FileManager.default.fileExists(atPath: copy.path))
            #expect(relative([mirror.originalPath(ofLinted: copy.path) ?? ""], to: base) == ["top/P.swift"])
        }
    }

    @Test("a linked file that can't have its own place is refused where `excluded` needs it there",
          arguments: ["../P.swift", "../P.swift\n  - ${UNSET}/x"])
    func linkedFileRefused(excluded: String) throws {
        let holder = LinkedHolder(
            testDescription: "",
            config: "included:\n  - Sources\nexcluded:\n  - \(excluded)\n" + Self.parent,
            files: Self.twoLinkedFiles.files,
            links: Self.twoLinkedFiles.links,
            linted: []
        )
        #expect(throws: MirrorUnsupportedSetupError.self) {
            try withMirror(of: holder, configs: Self.configsAbove) { _, _, _ in }
        }
    }
}
