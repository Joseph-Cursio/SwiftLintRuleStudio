//
//  PRCommentMarkdown.swift
//  SwiftLintRuleStudio
//
//  Text from a configuration, written so that GitHub shows it as it is
//

enum PRCommentMarkdown {
    /// `line` in Markdown. If GitHub would change one of its values, all of them are code.
    static func text(of line: ChangeLine) -> String {
        let isPlain = !startsLikeAList(line) && line.parts.allSatisfy { part in
            switch part {
            case .words:
                return true

            case .value(let value):
                return isShownAsWritten(value)
            }
        }
        guard !isPlain else { return line.text }
        return line.parts.map { part in
            switch part {
            case .words(let words):
                return words

            case .value(let value):
                return code(value)
            }
        }
        .joined()
    }

    /// `text` as code, which GitHub shows as it is: without bold type for stars, and without a link for `@name`.
    static func code(_ text: String) -> String {
        guard !text.isEmpty else { return "" }
        // Code within a line has no line breaks, and a blank line would end the list.
        let line = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).joined(separator: "\\n")
        // Counted as Markdown does, to which an accent after a backtick is a character of its own.
        let scalars = line.unicodeScalars
        let longestRun = scalars.split { $0 != "`" }.map(\.count).max() ?? 0
        let fence = String(repeating: "`", count: longestRun + 1)
        // A backtick can't touch the fence. One space at both ends is taken for padding, and dropped.
        let touchesFence = scalars.first == "`" || scalars.last == "`"
        let looksPadded = line.hasPrefix(" ") && line.hasSuffix(" ") && line.contains { $0 != " " }
        let padding = touchesFence || looksPadded ? " " : ""
        return fence + padding + line + padding + fence
    }

    /// Whether `line` begins with a setting's name that Markdown could take for the start of a list, such as `1.`.
    private static func startsLikeAList(_ line: ChangeLine) -> Bool {
        guard case .value(let name)? = line.parts.first else { return false }
        return name.first?.isLetter != true
    }

    /// Whether GitHub shows `value` as it is without help. Any character that could be Markdown, a mention, an
    /// emoji's name or part of a link says no, even where it happens to be harmless. So does the start of an issue's
    /// number, such as `GH-12`, or an advisory's.
    private static func isShownAsWritten(_ value: String) -> Bool {
        let harmless = value.allSatisfy { $0.isLetter || $0.isNumber || " _.,-+/()'\"%".contains($0) }
        // An underscore within a word is one; at the end of a word it can start or end italics.
        let hasLooseUnderscore = value.split { !($0.isLetter || $0.isNumber || $0 == "_") }
            .contains { $0.hasPrefix("_") || $0.hasSuffix("_") }
        let hasLostSpace = value.hasPrefix(" ") || value.hasSuffix(" ") || value.contains("  ")
        return harmless && !hasLooseUnderscore && !hasLostSpace && !value.contains(/(?i)www\.|\b(gh|cve|ghsa)-/)
    }
}
