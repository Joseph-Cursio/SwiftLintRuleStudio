//
//  MirrorExclusionRewriteTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The mirror writes each `excluded` entry to name in the container what it names in the
//  workspace, and refuses the entries it can't place.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct MirrorExclusionRewriteTests {

    /// An entry from a config read relative to `base`, in a container standing for `/a`;
    /// `/opt/kit` is copied in its outside folder.
    nonisolated struct Rewrite: CustomTestStringConvertible, Sendable {
        let testDescription: String
        let entry: String
        var base = "/a/ws"
        let written: String
    }

    nonisolated static let rewrites: [Rewrite] = [
        Rewrite(testDescription: "relative, below the anchor", entry: "Gen", written: "Gen"),
        Rewrite(testDescription: "climbing, but not past the anchor", entry: "../kit/G", written: "../kit/G"),
        Rewrite(testDescription: "relative, through `./`", entry: "./Gen", written: "./Gen"),
        Rewrite(testDescription: "relative, down and back up", entry: "Sources/../Gen", written: "Sources/../Gen"),
        // The second `..` takes the empty component away, so this climbs one folder.
        Rewrite(testDescription: "through a doubled slash", entry: "..//../ws/Gen", written: "..//../ws/Gen"),
        Rewrite(testDescription: "absolute", entry: "/a/ws/Gen", written: "../ws/Gen"),
        Rewrite(testDescription: "absolute, ending in `/.`", entry: "/a/ws/Gen/.", written: "../ws/Gen/"),
        Rewrite(testDescription: "absolute, ending in `/..`", entry: "/a/ws/Gen/Sub/..", written: "../ws/Gen/"),
        Rewrite(testDescription: "absolute, beside the workspace", entry: "/a/kit/G", written: "../kit/G"),
        Rewrite(testDescription: "absolute glob", entry: "/a/ws/G*", written: "../ws/G*"),
        Rewrite(testDescription: "absolute, the workspace itself", entry: "/a/ws", written: "../ws"),
        Rewrite(testDescription: "climbing past the anchor and back", entry: "../../a/ws/Gen", written: "../ws/Gen"),
        Rewrite(
            testDescription: "from a parent config at the anchor",
            entry: "/a/ws/Gen",
            base: "/a",
            written: "ws/Gen"
        ),
        Rewrite(
            testDescription: "from a parent config read in another case",
            entry: "/a/ws/Gen",
            base: "/a/WS",
            written: "../ws/Gen"
        ),
        Rewrite(
            testDescription: "from a parent config deeper down",
            entry: "/a/ws/Gen/",
            base: "/a/ws/Config/Lint",
            written: "../../../ws/Gen/"
        ),
        Rewrite(
            testDescription: "into a folder copied in the outside folder",
            entry: "/opt/kit/G",
            written: "../.swiftlint-rule-studio-outside/0/tree/G"
        ),
        Rewrite(
            testDescription: "naming nothing the mirror holds",
            entry: "/opt/other/G",
            written: "../.swiftlint-rule-studio-outside/absent/opt/other/G"
        ),
        Rewrite(
            testDescription: "climbing to something the mirror doesn't hold",
            entry: "../../opt/other/G/",
            written: "../.swiftlint-rule-studio-outside/absent/opt/other/G/"
        ),
        Rewrite(testDescription: "from the folder SwiftLint runs in", entry: "${PWD}/Gen", written: "${PWD}/Gen"),
    ]

    /// `/opt/kit`, copied in the mirror's outside folder.
    nonisolated static let outside = [
        WorkspaceMirrorPlan.ExternalFolder(
            original: URL(fileURLWithPath: "/opt/kit"),
            path: ".swiftlint-rule-studio-outside/0/tree"
        ),
    ]

    @Test("an `excluded` entry is written to name in the container what it names in the workspace", arguments: rewrites)
    func rewrite(_ rewrite: Rewrite) throws {
        let written = try MirrorPaths.mirroredExclusion(
            rewrite.entry,
            base: rewrite.base,
            anchor: "/a",
            outsideFolders: Self.outside
        )
        #expect(written == rewrite.written)

        // An inclusion of the same path has to name the same place, to cancel it or be cancelled.
        let included = MirrorPaths.mirroredInclusion(
            rewrite.entry,
            base: rewrite.base,
            workspaceRoot: URL(fileURLWithPath: "/a/ws"),
            anchor: "/a",
            outsideFolders: Self.outside
        )
        let isFromWorkingDirectory = rewrite.entry.hasPrefix("${PWD}")
        #expect(included == (isFromWorkingDirectory ? "../ws/Gen" : rewrite.written))
    }

    @Test("an entry in an outside folder inside another is written for the inner one's copy, in either order",
          arguments: ["/opt/kit/G", "/opt/kit"], [false, true])
    func nestedOutsideFolders(entry: String, innerFirst: Bool) throws {
        let outer = WorkspaceMirrorPlan.ExternalFolder(original: URL(fileURLWithPath: "/opt"), path: "outer/tree")
        let inner = WorkspaceMirrorPlan.ExternalFolder(original: URL(fileURLWithPath: "/opt/kit"), path: "inner/tree")
        let written = try MirrorPaths.mirroredExclusion(
            entry,
            base: "/a/ws",
            anchor: "/a",
            outsideFolders: innerFirst ? [inner, outer] : [outer, inner]
        )
        #expect(written == "../inner/tree" + entry.dropFirst("/opt/kit".count))
    }

    @Test("under /tmp, /var and /etc a /private spelling is placed as the mirror spells it; elsewhere not")
    func privateSpelling() throws {
        let written = try MirrorPaths.mirroredExclusion(
            "/private/tmp/a/ws/Gen", base: "/tmp/a/ws", anchor: "/tmp/a", outsideFolders: []
        )
        #expect(written == "../ws/Gen")
        #expect(MirrorPaths.unprivate("/private/Users/me/ws") == "/private/Users/me/ws")
    }

    @Test("from a folder a relative path spells with /private, a path climbs out of that too")
    func fromPrivateFolder() throws {
        let base = "/private/tmp/kit"
        let written = try MirrorPaths.mirroredExclusion("/a/ws/Gen", base: base, anchor: "/", outsideFolders: [])
        #expect(written == "../../../a/ws/Gen")
        let root = URL(fileURLWithPath: "/a/ws")
        let included = ["/a/ws/Gen", "/tmp/kit/Sub", "/tmp/kit"].map {
            MirrorPaths.mirroredInclusion($0, base: base, workspaceRoot: root, anchor: "/", outsideFolders: [])
        }
        #expect(included == ["../../../a/ws/Gen", "Sub", "../kit"])
    }

    @Test("`~/` is the home folder; a bare `~` SwiftLint takes as a name")
    func home() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(MirrorPaths.absolute("~/dev/ws/Gen", base: "/x") == home + "/dev/ws/Gen")
        #expect(MirrorPaths.absolute("~", base: "/x") == "/x/~")
    }

    @Test("`.` and empty components drop out of a path, `..` takes an empty one, and never climbs above `/`")
    func standardizing() {
        #expect(MirrorPaths.absolute("./Gen", base: "/a/ws") == "/a/ws/Gen")
        #expect(MirrorPaths.absolute("../../../Gen", base: "/a/ws") == "/Gen")
        #expect(MirrorPaths.absolute("..//../Gen", base: "/a/ws") == "/a/Gen")
        #expect(MirrorPaths.standardized(["/", "a", "", ".", "b"]) == ["/", "a", "b"])
    }

    @Test("an entry starting above an outside folder the mirror copies is refused")
    func aboveAnOutsideFolder() {
        #expect(throws: MirrorUnsupportedSetupError.self) {
            try MirrorPaths.mirroredExclusion(
                "/opt/*/G", base: "/a/ws", anchor: "/a", outsideFolders: Self.outside
            )
        }
    }
}
