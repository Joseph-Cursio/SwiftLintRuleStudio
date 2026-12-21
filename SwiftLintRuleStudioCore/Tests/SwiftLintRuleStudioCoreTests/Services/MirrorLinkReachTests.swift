//
//  MirrorLinkReachTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Which links SwiftLint can reach on the way to an `included` entry, and where it walks.
//

@testable import SwiftLintRuleStudioCore
import Testing

struct MirrorLinkReachTests {
    @Test("an entry spelled in another case reaches the folder, as on the volumes macOS defaults to")
    func caseVariant() {
        let reach = MirrorLinkReach.towardIncluded([["sources", "sub"]])

        #expect(reach.follows(linkAt: "Sources"))
        #expect(reach.follows(linkAt: "Sources/Sub"))
        #expect(!reach.follows(linkAt: "Tests"))
    }

    @Test("an accent matches in a pattern however the entry and the disk spell it")
    func accentSpelling() {
        #expect(MirrorLinkReach.towardIncluded([["Ge\u{301}*"]]).follows(linkAt: "G\u{e9}n"))
        #expect(MirrorLinkReach.towardIncluded([["G\u{e9}*"]]).follows(linkAt: "Ge\u{301}n"))
        #expect(!MirrorLinkReach.towardIncluded([["G\u{e9}*"]]).follows(linkAt: "Gen"))
    }

    @Test("braces reach anything in an entry SwiftLint expands as a glob, and nothing in one it doesn't")
    func braces() {
        // SwiftLint globs an entry only when it holds `*`, `?` or `[`; otherwise `{A,B}` is a name.
        #expect(MirrorLinkReach.towardIncluded([["Modules", "{Core,UI}", "*"]]).follows(linkAt: "Modules/Core"))
        #expect(MirrorLinkReach.towardIncluded([["Modules", "{Core,UI}", "*"]]).follows(linkAt: "Modules/Other"))
        #expect(!MirrorLinkReach.towardIncluded([["{Sources,Lib}"]]).follows(linkAt: "Sources"))
    }

    @Test("** reaches anything below it")
    func globstar() {
        let reach = MirrorLinkReach.towardIncluded([["Sources", "**"]])

        #expect(reach.follows(linkAt: "Sources/a/b"))
        #expect(!reach.follows(linkAt: "Tests/a"))
    }

    @Test("SwiftLint walks an entry and what lies beneath it, not what lies on the way to it")
    func within() {
        #expect(MirrorLinkReach.isWithin("Sources/loop", anyOf: [["Sources"]]))
        #expect(!MirrorLinkReach.isWithin("Sources/loop", anyOf: [["Tests"]]))
        #expect(!MirrorLinkReach.isWithin("Sources", anyOf: [["Sources", "Sub"]]))
        #expect(MirrorLinkReach.isWithin("Anything", anyOf: [[]]))
        #expect(!MirrorLinkReach.isWithin("Anything", anyOf: []))
    }

    @Test("The walk reaching a path starts at the deepest entry it lies within, unless one has ** or braces")
    func walkStartDepth() {
        #expect(MirrorLinkReach.walkStartDepth(of: "Sources/Gen/loop", in: [["Sources"]]) == 1)
        #expect(MirrorLinkReach.walkStartDepth(of: "Sources/Gen/loop", in: [["Sources"], ["Sources", "Gen"]]) == 2)
        #expect(MirrorLinkReach.walkStartDepth(of: "Sources/Gen/loop", in: [["Sour*"]]) == 1)
        #expect(MirrorLinkReach.walkStartDepth(of: "Sources/Gen/loop", in: [["Tests"]]) == nil)
        #expect(MirrorLinkReach.walkStartDepth(of: "Sources/Gen/loop", in: [["Sources", "**"]]) == nil)
        #expect(MirrorLinkReach.walkStartDepth(of: "Sources/Gen/loop", in: [["{Sources,Tests}*"]]) == nil)
        #expect(MirrorLinkReach.walkStartDepth(of: "../Shared/loop", in: [["..", "Shared"]]) == 2)
    }
}
