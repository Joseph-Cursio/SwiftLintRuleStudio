//
//  PRCommentMarkdownTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Values from a configuration in the pull request comment, as GitHub shows them.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct PRCommentMarkdownTests {
    /// The text of `markdown` as a list item shows it, and whether any of it is a link or bold or italic.
    private func shown(_ markdown: String) throws -> (text: String, isStyled: Bool) {
        let item = try AttributedString(markdown: "- \(markdown)")
        let isStyled = item.runs.contains {
            $0.link != nil || !($0.inlinePresentationIntent ?? []).subtracting(.code).isEmpty
        }
        return (String(item.characters), isStyled)
    }

    @Test("GitHub shows a value as the configuration has it", arguments: [
        "Sources/**/Generated", "Tests/__Snapshots__", "_build_", "~~old~~", "a\\*b", "[a-z](b)", "[x] done",
        "<T>", "&amp;", "`code`", "``", "`", "a``b`c", "https://example.com", "www.example.com", "me@example.com",
        "  two  spaces  ", " ", "$HOME/$USER", "#12", ":tada:", "My App (old)/Sources", "Ünïcode", "a|b", "!",
        "/.*\\*\\/", "a`\u{301}*b*", "`\u{301}*b*", "[`\u{300}-\u{36f}]", "{error: 1, warning: 2}",
    ])
    func value(_ value: String) throws {
        let line: ChangeLine = "Now excluded: \(value), \(value)"

        let result = try shown(PRCommentMarkdown.text(of: line))

        #expect(result.text == line.text)
        #expect(!result.isStyled)
    }

    /// Foundation's parser leaves these alone. GitHub adds them afterwards, except in code.
    @Test("A value GitHub itself would make something of is code", arguments: [
        "@Environment", "#12", "owner/repo#12", ":tada:", "$a$", "www.example.com",
        "Fixtures/GH-1", "gh-1", "CVE-2021-44228",
    ])
    func gitHubsOwn(value: String) {
        #expect(PRCommentMarkdown.text(of: "always: set to \(value)") == "always: set to `\(value)`")
    }

    @Test("Ordinary values stay as they are", arguments: [
        "Pods", ".build", "Sources/My App", "a_b", "160", "0.5", "Foo+Bar.swift", "C'est", "High-Level", "",
    ])
    func ordinary(value: String) {
        #expect(PRCommentMarkdown.text(of: "key: set to \(value)") == "key: set to \(value)")
    }

    @Test("A setting whose name starts like a list stays in its line", arguments: ["-", "+", "1.", "- x", "1) x"])
    func nameLikeAList(name: String) throws {
        let result = try shown(PRCommentMarkdown.text(of: "\(name) added"))

        #expect(result.text == "\(name) added")
    }

    @Test("Several lines in a value stay in one item", arguments: ["one\ntwo", "one\r\ntwo"])
    func lineBreaks(value: String) {
        #expect(PRCommentMarkdown.text(of: "key: set to \(value)") == "key: set to `one\\ntwo`")
    }

    @Test("A setting's name and both its values are code together")
    func wholeLine() throws {
        let changes = try ConfigChangeSummary(
            from: YAMLConfigurationEngine.parse("attributes:\n  always_on_same_line: ['@IBAction']\n"),
            to: YAMLConfigurationEngine.parse("attributes:\n  always_on_same_line: ['@objc']\n")
        )

        let line = try #require(changes.settingsChanged.first?.details.first)

        #expect(line.text == "always_on_same_line: [@IBAction] → [@objc]")
        #expect(PRCommentMarkdown.text(of: line) == "`always_on_same_line`: `[@IBAction]` → `[@objc]`")
    }

    @Test("Lines that read the same are the same, wherever their values are")
    func equality() {
        let path = "Pods"

        #expect(["Now excluded: \(path)"] as Set<ChangeLine> == ["Now excluded: Pods"])
        #expect("Now excluded: \(path)" as ChangeLine != "Now included: Pods")
    }
}
