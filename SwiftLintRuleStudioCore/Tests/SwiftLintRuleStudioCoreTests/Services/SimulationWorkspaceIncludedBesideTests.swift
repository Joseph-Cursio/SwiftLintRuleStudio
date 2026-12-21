//
//  SimulationWorkspaceIncludedBesideTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What the mirror holds for `included` entries that lead beside the workspace. SwiftLint 0.65.1
//  lints the same files in the workspace.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct SimulationWorkspaceIncludedBesideTests {
    /// A mirror of a workspace beside `<base>/Shared`, and where a path from the base is in it.
    private struct Mirrored {
        let base: URL
        /// The workspace's path from the base.
        let workspace: String
        let shadow: SimulationWorkspace

        func copy(of path: String) -> URL {
            let top = workspace.split(separator: "/").reduce(shadow.root) { folder, _ in
                folder.deletingLastPathComponent()
            }
            return top.appending(path: path)
        }

        /// Whether the mirror holds a file for `path`, and gives its real path for it.
        func holds(_ path: String) -> Bool {
            let copy = copy(of: path)
            let values = try? copy.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey])
            return values?.isRegularFile == true && shadow.originalPath(ofLinted: copy.path) == base.path + "/" + path
        }
    }

    /// `texts` holds more files, by their paths from the base.
    private func makeMirror(
        config: String,
        workspace path: String = "ws",
        texts: [String: String] = [:],
        links: [String: String] = [:]
    ) throws -> Mirrored {
        let base = PrivateLoop.makeBase(underPrivate: false)
        let sources = [path + "/Sources/A.swift", "Shared/S.swift", "Shared/T.swift", "Shared/Sub/U.swift"]
        let files = Dictionary(uniqueKeysWithValues: sources.map { ($0, "let one = 1\n") })
            .merging(texts) { $1 }
            .merging([path + "/.swiftlint.yml": config]) { $1 }
        func makeFolder(for file: URL) throws {
            let folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        do {
            for (file, text) in files {
                try makeFolder(for: base.appending(path: file))
                try text.write(to: base.appending(path: file), atomically: true, encoding: .utf8)
            }
            for (link, destination) in links {
                let url = base.appending(path: link)
                try makeFolder(for: url)
                try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: destination)
            }
            let workspace = Workspace(path: base.appending(path: path, directoryHint: .isDirectory))
            let shadow = try SimulationWorkspaceBuilder().makeWorkspace(for: workspace, baseConfigPath: nil)
            return Mirrored(base: base, workspace: path, shadow: shadow)
        } catch {
            try? FileManager.default.removeItem(at: base)
            throw error
        }
    }

    private func remove(_ mirrored: Mirrored) {
        mirrored.shadow.cleanup()
        try? FileManager.default.removeItem(at: mirrored.base)
    }

    @Test("a file an `included` entry names beside the workspace is mirrored, and no other there",
          arguments: ["", "excluded:\n  - Nope\n"])
    func includedFile(excluded: String) throws {
        let mirrored = try makeMirror(config: "included:\n  - Sources\n  - ../Shared/S.swift\n" + excluded)
        defer { remove(mirrored) }

        #expect(mirrored.holds("ws/Sources/A.swift"))
        #expect(mirrored.holds("Shared/S.swift"))
        #expect(!mirrored.holds("Shared/T.swift"))
    }

    @Test("a file and a folder `included` names in one folder beside the workspace are both mirrored")
    func includedFileAndFolder() throws {
        let mirrored = try makeMirror(config: "included:\n  - ../Shared/Sub\n  - ../Shared/S.swift\n")
        defer { remove(mirrored) }

        #expect(mirrored.holds("Shared/S.swift"))
        #expect(mirrored.holds("Shared/Sub/U.swift"))
        #expect(!mirrored.holds("Shared/T.swift"))
    }

    @Test("a link to a file `included` names beside the workspace is mirrored where the link is",
          arguments: ["", "excluded:\n  - Nope\n"])
    func includedFileLink(excluded: String) throws {
        let mirrored = try makeMirror(
            config: "included:\n  - ../Shared/L.swift\n" + excluded,
            links: ["Shared/L.swift": "S.swift"]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("Shared/L.swift"))
        #expect(try String(contentsOf: mirrored.copy(of: "Shared/L.swift"), encoding: .utf8) == "let one = 1\n")
    }

    @Test("a folder `included` names in another case is mirrored once, and its files map back as spelled",
          arguments: ["", "excluded:\n  - Nope\n"])
    func includedInAnotherCase(excluded: String) throws {
        // Mirrored under both names, the link in it would be made twice, which fails.
        let mirrored = try makeMirror(
            config: "included:\n  - ../SHARED\n  - Sources\n" + excluded,
            links: ["Shared/In": "Sub", "ws/Sources/K": "../../Shared"]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("Shared/S.swift"))
        #expect(mirrored.holds("SHARED/S.swift"))
        #expect(mirrored.holds("Shared/In/U.swift"))
    }

    @Test("a file `included` names in the folder holding the workspace is mirrored, and no other there",
          arguments: ["", "excluded:\n  - Nope\n"])
    func includedFileInHolder(excluded: String) throws {
        let mirrored = try makeMirror(
            config: "included:\n  - Sources\n  - ../Package.swift\n" + excluded,
            texts: ["Package.swift": "let one = 1\n", "Other.swift": "let one = 1\n"]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("Package.swift"))
        #expect(!mirrored.holds("Other.swift"))
    }

    @Test("with nothing excluded, a link beside the workspace that `included` names is mirrored with its files")
    func includedFolderLink() throws {
        let mirrored = try makeMirror(
            config: "included:\n  - Sources\n  - ../Lnk\n  - ../Lnk/Sub\n",
            links: ["Lnk": "Shared"]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("Lnk/S.swift"))
        #expect(mirrored.holds("Lnk/Sub/U.swift"))
    }

    @Test("with nothing excluded, files through a link to a folder holding the workspace are mirrored")
    func throughLinkToHolder() throws {
        let beside = try makeMirror(
            config: "included:\n  - Up/Shared\n  - Up/ws/Gen\n  - Up/Lnk/Sub\n",
            texts: ["ws/Gen/G.swift": "let one = 1\n"],
            links: ["ws/Up": "..", "Lnk": "Shared"]
        )
        defer { remove(beside) }
        #expect(beside.holds("ws/Up/Shared/S.swift"))
        #expect(beside.holds("ws/Up/ws/Gen/G.swift"))
        #expect(beside.holds("ws/Up/Lnk/Sub/U.swift"))

        let further = try makeMirror(
            config: "included:\n  - App/Up/Shared\n",
            workspace: "top/ws",
            links: ["top/ws/App/Up": "../../.."]
        )
        defer { remove(further) }
        #expect(further.holds("top/ws/App/Up/Shared/S.swift"))
    }

    @Test("an entry that climbs above the folder holding the workspace and back finds its files",
          arguments: ["", "excluded:\n  - Nope\n"])
    func climbsAndReturns(excluded: String) throws {
        let mirrored = try makeMirror(
            config: "included:\n  - ../../top/ws/Sources\n" + excluded,
            workspace: "top/ws"
        )
        defer { remove(mirrored) }

        let entry = mirrored.shadow.root.appending(path: "../../top/ws/Sources/A.swift").standardizedFileURL
        #expect(FileManager.default.fileExists(atPath: entry.path))
    }

    @Test("the config beside a link on the way to a named file is mirrored, where nothing hides it")
    func configBesideLink() throws {
        // SwiftLint looks for one up the path as spelled: from top, through the link, to top/Side.
        let mirrored = try makeMirror(
            config: "included:\n  - ../Side/up/Kit/K.swift\nexcluded:\n  - Nope\n",
            workspace: "top/ws",
            texts: [
                "top/Kit/K.swift": "let one = 1\n",
                "top/Side/.swiftlint.yml": "line_length: 100\n",
                ".swiftlint.yml": "disabled_rules:\n  - identifier_name\n",
            ],
            links: ["top/Side/up": ".."]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("top/Side/up/Kit/K.swift"))
        #expect(mirrored.shadow.configs.map(\.relativePath).sorted()
            == ["../../.swiftlint.yml", "../Side/.swiftlint.yml", ".swiftlint.yml"])
    }

    @Test("an entry that leads to the top of the disk and finds nothing doesn't hold up the mirror",
          .timeLimit(.minutes(1)),
          arguments: ["Up", "Up/nothing-here", "../../../../../../nothing-here"])
    func topOfDisk(entry: String) throws {
        let mirrored = try makeMirror(
            config: "included:\n  - Sources\n  - \(entry)\nexcluded:\n  - Nope\n",
            links: ["ws/Up": "/", "ws/Sources/K": "../../Shared"]
        )
        defer { remove(mirrored) }

        #expect(FileManager.default.fileExists(atPath: mirrored.shadow.root.appending(path: "Sources/A.swift").path))
    }

    @Test("a link named like a Swift file stays a link to what isn't one, which SwiftLint may skip")
    func linkToAnotherKindOfFile() throws {
        let mirrored = try makeMirror(
            config: "excluded:\n  - Nope\n",
            texts: ["ws/Sources/notes.txt": "let one = 1\n"],
            links: ["ws/Sources/L.swift": "notes.txt"]
        )
        defer { remove(mirrored) }

        #expect(mirrored.copy(of: "ws/Sources/L.swift").resolvingSymlinksInPath().lastPathComponent == "notes.txt")
        #expect(mirrored.holds("ws/Sources/L.swift"))
    }

    @Test("files behind a link to a folder holding the workspace that the mirror can't hold are refused",
          arguments: [
              "included:\n  - U*/Shared\n",
              "included:\n  - U*/Shared/S.swift\nexcluded:\n  - Nope\n",
              "included:\n  - Lnk/up/Shared/S.swift\n",
              "included:\n  - Lnk/up/Shared/S.swift\nexcluded:\n  - Nope\n",
              "included:\n  - Self/U*/Shared\n",
          ])
    func unheldFilesAreRefused(config: String) throws {
        let error = #expect(throws: MirrorUnsupportedSetupError.self) {
            let links = ["ws/Up": "..", "ws/Self": ".", "ws/Lnk": "../Near", "Near/up": ".."]
            remove(try makeMirror(config: config, links: links))
        }
        #expect(error?.reason.contains("a folder that holds the workspace") == true, "\(error?.reason ?? "")")
    }

    @Test("what `included` names beside the workspace is there, though a link leads to a folder holding it too",
          arguments: ["../Side/S.swift", "../Side"])
    func namedBesideLinkToHolder(entry: String) throws {
        let mirrored = try makeMirror(
            config: "included:\n  - ../../kit/K*/ws/Sources\n  - \(entry)\n",
            workspace: "top/ws",
            texts: ["top/Side/S.swift": "let one = 1\n"],
            links: ["kit/Up": "../top", "kit/K0": "../top"]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("top/Side/S.swift"))
        #expect(mirrored.holds("kit/K0/ws/Sources/A.swift"))
    }

    @Test("a second copy of the workspace, behind a link, that `excluded` doesn't reach is refused")
    func unexcludedCopy() throws {
        let error = #expect(throws: MirrorUnsupportedSetupError.self) {
            remove(try makeMirror(
                config: "included:\n  - ../../kit\nexcluded:\n  - Gen\n",
                workspace: "top/ws",
                texts: ["top/ws/Gen/G.swift": "let one = 1\n", "kit/K.swift": "let one = 1\n"],
                links: ["kit/up": "../top"]
            ))
        }
        #expect(error?.reason.contains("differently in a copy of it") == true, "\(error?.reason ?? "")")
    }

    @Test("a pattern that matches a link to a folder holding the workspace and finds nothing there is no matter")
    func harmlessPattern() throws {
        let mirrored = try makeMirror(
            config: "included:\n  - \"*/Gen\"\n",
            texts: ["ws/App/Gen/G.swift": "let one = 1\n"],
            links: ["ws/Up": ".."]
        )
        defer { remove(mirrored) }

        #expect(mirrored.holds("ws/App/Gen/G.swift"))
    }
}
