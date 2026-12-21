//
//  SwiftLintFilenameMatcher.swift
//  SwiftLintRuleStudio
//
//  One `excluded` pattern, matched exactly as SwiftLint matches it.
//

import Foundation

/// SwiftLint's `FilenameMatcher`, the slips included, where ``MirrorExclusions`` counts only on
/// what is sure to match. It ignores case.
nonisolated struct SwiftLintFilenameMatcher: Sendable {
    /// How SwiftLint counts a path holding a character that takes two UTF-16 units: an emoji, or
    /// an accent written as a letter and a mark.
    enum Counting: CaseIterable, Sendable {
        /// SwiftLint 0.65.1, with swift-filename-matcher 2.0.1, measures a path in characters but
        /// matches it as UTF-16, so each such character cuts one unit off the end of the path.
        case miscounted
        /// From swift-filename-matcher 2.0.2 it reads the whole path.
        case whole
    }

    /// Whether a pattern matches a path.
    enum Verdict {
        case matches
        case differs
        case unknown
    }

    private let expression: NSRegularExpression
    private let counting: Counting
    /// Whether the pattern has a `*` before its end, which then has to give text back.
    private let hasInteriorStar: Bool

    /// Nil when the pattern makes no regular expression; SwiftLint stops on one.
    init?(pattern: String, counting: Counting) {
        let translated = MirrorExclusions.translate(pattern, counting: counting)
        guard let compiled = try? NSRegularExpression(
            pattern: "\\A(?s:" + translated + ")\\Z",
            options: .caseInsensitive
        ) else { return nil }
        expression = compiled
        self.counting = counting
        hasInteriorStar = (translated.hasSuffix(".*") ? translated.dropLast(2) : translated[...]).contains(".*")
    }

    /// The matchers SwiftLint makes for an `excluded` entry's absolute path, nil where it stops.
    static func matchers(forExcluded pattern: String, counting: Counting) -> [Self?] {
        MirrorExclusions.matcherPatterns(pattern).map { Self(pattern: $0, counting: counting) }
    }

    /// Whether the pattern matches `path`.
    ///
    /// Where SwiftLint cuts a path in the middle of an emoji, the expression still reads the whole
    /// of it, so this looks at that much. But a `*` giving text back steps over where it started,
    /// and may never stop. It doesn't in SwiftLint either, so this doesn't try: `unknown`.
    func match(_ path: String) -> Verdict {
        let units = path.utf16
        var length = counting == .whole ? units.count : path.count
        if length < units.count, UTF16.isTrailSurrogate(units[units.index(units.startIndex, offsetBy: length)]) {
            guard !hasInteriorStar else { return .unknown }
            length += 1
        }
        let range = NSRange(location: 0, length: length)
        return expression.firstMatch(in: path, range: range) == nil ? .differs : .matches
    }
}
