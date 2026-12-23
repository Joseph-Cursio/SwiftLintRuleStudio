import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// The steps about the comment **Copy for PR** puts on the clipboard.
extension RuleStudioSteps {
    static func definePullRequests(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("Copy for PR copies:") { @MainActor world, context in
            try expectEqual(
                rows: lines(of: world.pullRequestComment()),
                lines(of: context.docString().content),
                what: "The comment"
            )
        }
        try registry.define("GitHub shows {string} in the comment") { @MainActor world, context in
            let shown = try blocks(of: world.pullRequestComment()).map { String($0.characters) }
            try expect(
                shown.contains(context.arguments[0].text),
                "GitHub shows these lines: \(shown.joined(separator: " | "))"
            )
        }
        try registry.define("the comment links these rules:") { @MainActor world, context in
            // A rule's line starts with [+], [-] or [~]. Elsewhere, code is a path or a setting.
            let rules = try blocks(of: world.pullRequestComment()).filter { block in
                ["[+]", "[-]", "[~]"].contains(String(block.characters.prefix(3)))
            }
            // A name with a link is a link to Foundation, no longer code.
            let names = rules.flatMap { block in
                block.runs
                    .filter { $0.link != nil || $0.inlinePresentationIntent?.contains(.code) == true }
                    .map { [String(block[$0.range].characters), $0.link?.absoluteString ?? ""] }
            }
            try checkRows(names, against: context.dataTable(), columns: ["rule", "page"], what: "The comment")
        }
    }

    /// The headings, paragraphs and list items a reader sees, one after another. Foundation reads Markdown with
    /// GitHub's own parser, cmark-gfm.
    private static func blocks(of markdown: String) throws -> [AttributedSubstring] {
        let text = try AttributedString(markdown: markdown)
        return text.runs[\.presentationIntent].map { text[$0.1] }
    }
}
