//
//  MirrorEntryIndexTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  The index answers as comparing a folder with each entry does.
//

@testable import SwiftLintRuleStudioCore
import Testing

struct MirrorEntryIndexTests {
    private let index = MirrorEntryIndex([["Sources", "Core"], ["..", "Kit"], ["G\u{e9}n"], ["Mod*", "UI"]])

    @Test("a folder at or on the way to an entry, in any case and however an accent is stored")
    func atOrBelow() {
        for path in ["Sources", "sources/CORE", "..", "../Kit", "Ge\u{301}n", "Modules", "Modules/UI"] {
            #expect(index.hasEntry(atOrBelow: path), "\(path)")
        }
        for path in ["Tests", "Sources/Core/Sub", "Sources/UI", "Modules/Core", "Kit"] {
            #expect(!index.hasEntry(atOrBelow: path), "\(path)")
        }
    }

    @Test("an entry past a folder, not the folder itself")
    func below() {
        #expect(index.hasEntry(below: "Sources"))
        #expect(index.hasEntry(below: "Modules"))
        #expect(!index.hasEntry(below: "Sources/Core"))
        #expect(!index.hasEntry(below: "Modules/UI"))
    }

    @Test("what an entry holds, and how deep the walk that gets there starts")
    func holds() {
        #expect(index.walkStartDepth(of: "Sources/Core/Sub") == 2)
        #expect(index.walkStartDepth(of: "Modules/UI/Sub") == 2)
        #expect(index.walkStartDepth(of: "Sources") == nil)
        #expect(index.holds("g\u{c9}n/Sub"))
        #expect(!index.holds("Sources"))
        #expect(MirrorEntryIndex([[]]).walkStartDepth(of: "Anything") == 0)
        #expect(MirrorEntryIndex([["Sources"], ["Sources", "Core"]]).walkStartDepth(of: "Sources/Core/Sub") == 2)
        #expect(MirrorEntryIndex([["Sources"], ["**"]]).walkStartDepth(of: "Sources/Core") == nil)
    }
}
