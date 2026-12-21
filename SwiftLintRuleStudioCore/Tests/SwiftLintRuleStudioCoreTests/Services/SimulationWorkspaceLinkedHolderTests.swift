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
            testDescription: "one `included` names, and a link to a file further out",
            config: "included:\n  - Sources\n  - ../P.swift\nexcluded:\n  - Nope\n",
            files: ["top/P.swift", "zoo/F.swift"],
            links: ["top/ws/Sources/M.swift": "../../../zoo/F.swift"],
            linted: ["top/P.swift", "top/ws/Sources/A.swift", "zoo/F.swift"]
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
}
