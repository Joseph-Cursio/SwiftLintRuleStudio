//
//  MirrorPathsRouteTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The links on the way to an `included` entry, and how the disk spells its path.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct MirrorPathsRouteTests {
    /// A folder holding `top/ws/Sources`, `Real/Gen`, `file.txt` and `links`.
    private func makeBase(links: [String: String]) throws -> URL {
        let base = URL.temporaryDirectory
            .appending(path: "MirrorPathsRouteTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        for folder in ["top/ws/Sources", "Real/Gen"] {
            try FileManager.default.createDirectory(at: base.appending(path: folder), withIntermediateDirectories: true)
        }
        try "".write(to: base.appending(path: "file.txt"), atomically: true, encoding: .utf8)
        for (path, destination) in links {
            let link = base.appending(path: path).path
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: destination)
        }
        return base.resolvingSymlinksInPath()
    }

    private func route(_ path: String, in base: URL) -> MirrorPaths.Route {
        MirrorPaths.route(
            along: path.split(separator: "/").map(String.init),
            under: base.pathComponents,
            toward: base.path + "/top/ws"
        )
    }

    @Test("the way stops at the first link to a folder, and a link to a file isn't one")
    func firstLink() throws {
        let base = try makeBase(links: ["ToFolder": "Real", "ToFile": "file.txt"])
        defer { try? FileManager.default.removeItem(at: base) }

        #expect(route("ToFolder/Gen", in: base).link == base.path + "/ToFolder")
        #expect(route("ToFile", in: base).link == nil)
        #expect(route("Real/Gen", in: base).link == nil)
        #expect(route("Real/Gen", in: base).end == base.path + "/Real/Gen")
    }

    @Test("the way goes on through a link to a folder holding the workspace")
    func throughHolder() throws {
        let base = try makeBase(links: ["Real/Up": "../top"])
        defer { try? FileManager.default.removeItem(at: base) }
        let holder = MirrorHosted.FolderLink(path: base.path + "/Real/Up", target: base.path + "/top")

        let past = route("Real/Up/ws/Sources", in: base)
        #expect(past.holders == [holder])
        #expect(past.link == nil)
        #expect(past.end == base.path + "/top/ws/Sources")
        #expect(!past.endsAboveWorkspace)
        #expect(!past.endsAtLink)

        let ending = route("Real/Up", in: base)
        #expect(ending.holders == [holder])
        #expect(ending.endsAboveWorkspace)
        #expect(ending.endsAtLink)
    }

    @Test("a link past one to a folder holding the workspace ends the way")
    func linkPastHolder() throws {
        let base = try makeBase(links: ["Real/Up": "../top", "top/Out": "../Real"])
        defer { try? FileManager.default.removeItem(at: base) }

        let through = route("Real/Up/Out/Gen", in: base)
        #expect(through.holders.map(\.path) == [base.path + "/Real/Up"])
        #expect(through.link == base.path + "/top/Out")
    }

    @Test("a path is spelled as the disk has it, a link by its own name, and a missing one as written")
    func spelling() throws {
        let base = try makeBase(links: ["ToFolder": "Real", "Dangling": "Nowhere"])
        defer { try? FileManager.default.removeItem(at: base) }
        let ignoresCase = try base.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey])
            .volumeSupportsCaseSensitiveNames == false
        try #require(ignoresCase, "the temporary directory's volume minds case")

        let under = base.pathComponents
        #expect(MirrorPaths.asOnDisk(["REAL", "gen"], under: under) == base.path + "/Real/Gen")
        #expect(MirrorPaths.asOnDisk(["tofolder"], under: under) == base.path + "/ToFolder")
        #expect(MirrorPaths.asOnDisk(["dangling"], under: under) == base.path + "/Dangling")
        #expect(MirrorPaths.asOnDisk(["Missing", "x"], under: under) == base.path + "/Missing/x")
    }
}
