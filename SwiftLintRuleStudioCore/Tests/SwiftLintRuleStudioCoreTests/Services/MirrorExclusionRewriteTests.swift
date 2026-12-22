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
        // By way of the folder that holds the container, so that it isn't `../ws/Gen`.
        Rewrite(
            testDescription: "with a folder above the workspace in another case",
            entry: "/A/ws/Gen/",
            written: "../../\(MirrorScope.containerPattern)/ws/Gen/"
        ),
        Rewrite(
            testDescription: "climbing to a folder above the workspace in another case, from deeper down",
            entry: "../../../A/WS/G*",
            base: "/a/ws/Config",
            written: "../../../\(MirrorScope.containerPattern)/WS/G*"
        ),
        Rewrite(
            testDescription: "the anchor in another case",
            entry: "/A",
            written: "../../\(MirrorScope.containerPattern)"
        ),
        Rewrite(
            testDescription: "into a folder copied in the outside folder, in another case",
            entry: "../../OPT/kit/G",
            written: "../.swiftlint-rule-studio-outside/0/tree/G"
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
        // Whether SwiftLint matches this one depends on the other configs, so it isn't placed.
        let inAnotherCase = try MirrorPaths.mirroredExclusion(
            "/PRIVATE/tmp/a/ws/Gen", base: "/tmp/a/ws", anchor: "/tmp/a", outsideFolders: []
        )
        #expect(inAnotherCase == "../.swiftlint-rule-studio-outside/absent/PRIVATE/tmp/a/ws/Gen")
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

    @Test("a container's pattern has as many characters as any name for one")
    func containerPattern() {
        #expect(MirrorScope.containerPattern.count == MirrorScope.newContainerName().count)
        #expect(MirrorScope.containerPattern.allSatisfy { $0 == "?" })
    }

    @Test("of two outside folders that differ only in case, an entry is in the one it spells", arguments: [
        ("/opt/kit/B.swift", "lower/tree/B.swift"), ("/opt/KIT/B.swift", "upper/tree/B.swift"),
    ], [true, false])
    func outsideFoldersInTwoCases(entry: (written: String, place: String), lowerFirst: Bool) throws {
        // As a volume that tells names apart by case may hold them.
        let lower = WorkspaceMirrorPlan.ExternalFolder(original: URL(fileURLWithPath: "/opt/kit"), path: "lower/tree")
        let upper = WorkspaceMirrorPlan.ExternalFolder(original: URL(fileURLWithPath: "/opt/KIT"), path: "upper/tree")
        let mirrored = try MirrorPaths.mirroredExclusion(
            entry.written,
            base: "/a/ws",
            anchor: "/a",
            outsideFolders: lowerFirst ? [lower, upper] : [upper, lower]
        )
        #expect(mirrored == "../" + entry.place)
    }

    /// What an entry from a config read relative to `base` is written as in the outside folder, where `/a` holds
    /// the workspace, and `/opt/kit`, `/opt/KIT` and `/A/ws` are copied there.
    private func further(_ entry: String, base: String = "/a/ws") throws -> [String] {
        let folders = [("/opt/kit", "lower"), ("/opt/KIT", "upper"), ("/A/ws", "above"), ("/a/kit", "kit")]
        return try MirrorPaths.furtherExclusions(
            for: entry,
            naming: MirrorPaths.exclusionPattern(
                entry,
                base: URL(fileURLWithPath: base),
                workspaceRoot: URL(fileURLWithPath: "/a/ws")
            ),
            base: base,
            anchor: "/a",
            copies: folders.map { path, copy in
                .init(folder: .init(original: URL(fileURLWithPath: path), path: copy)) {
                    [path + "/A.swift", path + "/Gen/G.swift"]
                }
            }
        )
    }

    @Test("an entry is written for each outside folder it lies in ignoring case", arguments: [
        ("/opt/kit/G*/", ["../lower/G*/", "../upper/G*/"]),
        ("../../opt/KIT", ["../lower", "../upper"]),
        ("Gen", ["../above/Gen"]),
        ("${PWD}/Gen", ["../above/Gen"]),
        ("../ws/", ["../above/"]),
        ("..", ["../above/"]),
        // Of `/A/ws` it takes nothing, or all.
        ("../k*", []),
        ("../*/Sources", []),
        ("../w*", ["../above"]),
        // `/a/kit` has its own place in the container, where the entry names it as written.
        ("../KIT/G", []),
        ("/opt/other", []),
    ])
    func furtherOutsideFolders(entry: String, written: [String]) throws {
        #expect(try further(entry) == written)
    }

    @Test("from a config deeper down, an entry climbs further to an outside folder")
    func furtherFromDeeperDown() throws {
        #expect(try further("../Gen", base: "/a/ws/Config") == ["../../above/Gen"])
    }

    @Test("a pattern that takes part of a folder it starts above is refused")
    func patternTakingPartOfFolder() {
        #expect(throws: MirrorUnsupportedSetupError.self) { try further("../*/Gen") }
    }

    @Test("an entry starting above an outside folder the mirror copies is refused, in any case",
          arguments: ["/opt/*/G", "/OPT/*/G"])
    func aboveAnOutsideFolder(entry: String) {
        #expect(throws: MirrorUnsupportedSetupError.self) {
            try MirrorPaths.mirroredExclusion(
                entry, base: "/a/ws", anchor: "/a", outsideFolders: Self.outside
            )
        }
    }
}
