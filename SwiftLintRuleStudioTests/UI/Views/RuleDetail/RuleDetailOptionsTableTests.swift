//
//  RuleDetailOptionsTableTests.swift
//  SwiftLintRuleStudioTests
//
//  The options table in SwiftLint's documentation, which Rule Detail's Description leaves out
//

import Foundation
@testable import SwiftLintRuleStudio
import Testing

@MainActor
struct RuleDetailOptionsTableTests {
    /// An option as SwiftLint's documentation writes it: each name and value on a line of its own.
    private func option(_ name: String, _ value: String) -> String {
        "  <tr>\n  <td>\n  \(name)\n  </td>\n  <td>\n  \(value)\n  </td>\n  </tr>"
    }

    private func table(_ rows: String...) -> String {
        let head = "  <table>\n  <thead>\n  <tr><th>Key</th><th>Value</th></tr>\n  </thead>\n  <tbody>\n"
        return head + rows.joined(separator: "\n") + "\n  </tbody>\n  </table>"
    }

    @Test("The options' names and values go with their table, nested tables too (#375)")
    func stripsOptionNamesAndValues() {
        let levels = table(option("warning", "3"), option("error", "0"))
        let options = table(option("min_length", levels), option("excluded", "[&quot;id&quot;]"))
        let content = """
        # Type Name

        Type names shouldn't be too short.

        * **Identifier:** `type_name`
        * **Default configuration:**
        \(options)

        ## Non Triggering Examples
        """
        let processed = RuleDetailView.processContentForDisplayForTesting(content)
        let lines = processed.components(separatedBy: .newlines).filter { !$0.isEmpty }
        #expect(lines == ["Type names shouldn't be too short.", "## Non Triggering Examples"])
    }

    @Test("Text after a default configuration with no table stays, and so does a table of its own")
    func keepsTextWithoutOptionsTable() {
        let content = """
        * **Default configuration:** warning

        Use it with care.
        <table>
        <tr><td>Kept</td></tr>
        </table>
        """
        let processed = RuleDetailView.processContentForDisplayForTesting(content)
        #expect(processed.contains("Use it with care."))
        #expect(processed.contains("<tr><td>Kept</td></tr>"))
    }

    @Test("A table that is never closed ends at the next section")
    func unclosedOptionsTable() {
        let content = "* **Default configuration:**\n<table>\n<td>\nseverity\n## Examples\nSome examples."
        let processed = RuleDetailView.processContentForDisplayForTesting(content)
        #expect(processed == "## Examples\nSome examples.")
    }
}
