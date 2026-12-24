//
//  MirrorBaselineTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Which file a baseline's key names, by the forms SwiftLint has written.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct MirrorBaselineTests {
    @Test("a baseline's key with a slash in front, as an older SwiftLint wrote it, is moved too (#335)")
    func baselineKeysWithSlash() {
        let places = [
            MirrorBaseline.Place(real: "/tmp/me/App", mirror: nil, lintRoot: "/private/var/m/App"),
            MirrorBaseline.Place(real: "/Users/me/Shared", mirror: "/m/Shared"),
        ]

        #expect(MirrorBaseline.move("/Users/me/Shared/S.swift", to: places)?.contains("m/Shared/S.swift") == true)
        #expect(MirrorBaseline.move("/tmp/me/App/A.swift", to: places) == ["A.swift"])
        // SwiftLint reads a relative key as the path without `/private`, and a whole one as it is.
        #expect(MirrorBaseline.move("private/tmp/me/App/A.swift", to: places) == ["private/var/m/App/A.swift"])
    }

    @Test("a baseline's key in the workspace's own tmp folder isn't taken for one in /tmp (#335)")
    func baselineKeysInFolderNamedTmp() throws {
        let entry = MirrorBaseline.setting("tmp/T.swift", as: ["violation": ["ruleIdentifier": "force_cast"]])
        var moves = MirrorBaseline.Moves(places: [
            MirrorBaseline.Place(real: "/", mirror: "/m"),
            MirrorBaseline.Place(real: "/Users/me/App", mirror: nil),
        ])
        moves.ruleIds = ["force_cast"]

        #expect(throws: Never.self) { try moves.check([entry], from: URL(filePath: "/baseline.json")) }
        #expect(moves.keys(for: "tmp/T.swift")?.contains("tmp/T.swift") == true)
    }
}
