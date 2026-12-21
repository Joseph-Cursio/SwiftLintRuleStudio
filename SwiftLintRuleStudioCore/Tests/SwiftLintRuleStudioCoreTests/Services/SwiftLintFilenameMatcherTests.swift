//
//  SwiftLintFilenameMatcherTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  How SwiftLint matches a path against an `excluded` pattern. Each verdict is what its own
//  matcher, swift-filename-matcher 2.0.1 (`miscounted`) and 2.0.2 (`whole`), gives.
//

@testable import SwiftLintRuleStudioCore
import Testing

struct SwiftLintFilenameMatcherTests {
    nonisolated struct Match: Sendable, CustomTestStringConvertible {
        let pattern: String
        let path: String
        let miscounted: SwiftLintFilenameMatcher.Verdict
        let whole: SwiftLintFilenameMatcher.Verdict

        var testDescription: String { "\(pattern) against \(path)" }

        init(
            _ pattern: String,
            _ path: String,
            _ miscounted: SwiftLintFilenameMatcher.Verdict,
            whole: SwiftLintFilenameMatcher.Verdict? = nil
        ) {
            self.pattern = pattern
            self.path = path
            self.miscounted = miscounted
            self.whole = whole ?? miscounted
        }
    }

    nonisolated static let matches: [Match] = [
        Match("/ws/Vendor", "/ws/Vendor", .matches),
        Match("/ws/vendor", "/ws/Vendor", .matches),
        Match("/ws/Vendor", "/ws/Vendor/V.swift", .differs),
        Match("/ws/Vendor/**", "/ws/Vendor/V.swift", .matches),
        Match("/ws/**/Gen", "/ws/Gen", .matches),
        Match("/ws/**/Gen", "/ws/App/Core/Gen", .matches),
        // Read a character short, the path is the pattern, or no longer is.
        Match("/w\u{1F600}/Vendo", "/w\u{1F600}/Vendor", .matches, whole: .differs),
        Match("/w\u{1F600}/Vendor", "/w\u{1F600}/Vendor", .differs, whole: .matches),
        Match("/w\u{1F600}/Vendor/**", "/w\u{1F600}/Vendor/V.swift", .matches),
        // An accent written as a letter and a mark isn't the one written as a single character.
        Match("/\u{e9}", "/\u{e9}", .matches),
        Match("/\u{e9}", "/e\u{301}", .differs),
        // Past a set, the pattern goes on a character too far for each one that takes two units.
        Match("/[G\u{1F600}]en", "/Gen", .differs, whole: .matches),
        Match("/[G\u{1F600}]en", "/Gn", .matches, whole: .differs),
        Match("/[a&]", "/&", .differs, whole: .matches),
    ]

    @Test("a pattern matches a path as in SwiftLint's own matcher", arguments: matches)
    func verdict(_ match: Match) throws {
        let miscounted = try #require(SwiftLintFilenameMatcher(pattern: match.pattern, counting: .miscounted))
        let whole = try #require(SwiftLintFilenameMatcher(pattern: match.pattern, counting: .whole))

        #expect(miscounted.match(match.path) == match.miscounted)
        #expect(whole.match(match.path) == match.whole)
    }

    @Test("a star before the end of a pattern isn't tried on a path cut in an emoji, where it may never stop")
    func endlessSearch() throws {
        let pattern = "/*-/-"
        let miscounted = try #require(SwiftLintFilenameMatcher(pattern: pattern, counting: .miscounted))
        let whole = try #require(SwiftLintFilenameMatcher(pattern: pattern, counting: .whole))
        let ending = try #require(SwiftLintFilenameMatcher(pattern: "/*", counting: .miscounted))

        #expect(miscounted.match("/\u{1F600}") == .unknown)
        #expect(whole.match("/\u{1F600}") == .differs)
        // Cut elsewhere, or with the star at the end, it stops.
        #expect(miscounted.match("/\u{1F600}ab") == .differs)
        #expect(ending.match("/\u{1F600}") == .matches)
    }
}
