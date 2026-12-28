import LintStudioCore
import SwiftUI

/// Finds the lines of the options table that SwiftLint's documentation has under "Default configuration".
///
/// An option's name and value are on lines of their own, between the tags, and an option with levels has a table of
/// its own inside, so it takes the depth to tell where the table ends.
private struct OptionsTable {
    private var isExpected = false
    private var depth = 0

    /// The "Default configuration" line was read: a table may come next.
    mutating func expect() {
        isExpected = true
    }

    /// Whether this line, trimmed, belongs to the table.
    mutating func contains(_ line: String) -> Bool {
        let opened = line.components(separatedBy: "<table>").count - 1
        guard depth > 0 || (isExpected && opened > 0) else {
            // Text before any table means there is none.
            if !line.isEmpty { isExpected = false }
            return false
        }
        isExpected = false
        // A table that is never closed ends at the next section.
        guard !line.hasPrefix("## ") else {
            depth = 0
            return false
        }
        depth = max(0, depth + opened - (line.components(separatedBy: "</table>").count - 1))
        return true
    }
}

extension RuleDetailView {
    func processContentForDisplay(content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        var processedLines: [String] = []
        var optionsTable = OptionsTable()
        var skipRationale = false

        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Skip the main title (we already show it in the header)
            if index == 0, isMainTitle(trimmed) {
                continue
            }

            // Skip the table of options, whatever is in it
            if optionsTable.contains(trimmed) { continue }

            // Skip metadata section (we show this info in badges/configuration)
            if isMetadataLine(trimmed) {
                if isDefaultConfigLine(trimmed) { optionsTable.expect() }
                continue
            }

            // Skip rationale/why section (shown separately in "Why This Matters")
            let rationaleResult = handleRationale(trimmed, skipRationale: skipRationale)
            skipRationale = rationaleResult.0
            if rationaleResult.1 { continue }

            // Add a blank line before "Non Triggering Examples" for visual separation
            if trimmed.hasPrefix("## Non") {
                processedLines.append("")
            }

            processedLines.append(line)
        }

        return processedLines.joined(separator: "\n")
    }

    private func isMainTitle(_ trimmed: String) -> Bool {
        trimmed.hasPrefix("<h1>") || trimmed.hasPrefix("# ")
    }

    private func isMetadataLine(_ trimmed: String) -> Bool {
        trimmed.contains("* **") || trimmed.hasPrefix("* **")
    }

    private func isDefaultConfigLine(_ trimmed: String) -> Bool {
        trimmed.contains("default configuration:") || trimmed.contains("Default configuration:")
    }

    private func handleRationale(_ trimmed: String, skipRationale: Bool) -> (Bool, Bool) {
        if trimmed.hasPrefix("##") {
            let heading = trimmed.lowercased()
            if heading.contains("rationale") || heading.contains("why") {
                return (true, true)
            }
            if skipRationale {
                return (false, false)
            }
        }
        if skipRationale {
            return (true, true)
        }
        return (skipRationale, false)
    }

    func convertMarkdownToHTML(content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        var processedLines: [String] = []
        var inCodeBlock = false
        var codeBlockLanguage = ""
        var hasPendingBlankLines = false
        var previousLine: ConvertedLineKind?  // nil until the first content line

        for line in lines {
            // Markdown separates paragraphs with blank lines, but SwiftUI's Text drops the
            // HTML paragraph margins: a gap only shows as an actual empty line. So a run of
            // blank lines after a paragraph becomes "<br><br>" (one empty line). After a
            // heading or other block it stays a single "<br>", and blank lines before any
            // content, or at the end, add nothing. Blank lines inside code are kept as-is.
            if !inCodeBlock, line.trimmingCharacters(in: .whitespaces).isEmpty {
                hasPendingBlankLines = true
                continue
            }
            if hasPendingBlankLines {
                switch previousLine {
                case nil: break
                case .text: processedLines.append("<br><br>")
                case .block: processedLines.append("<br>")
                }
                hasPendingBlankLines = false
            }

            let wasInCodeBlock = inCodeBlock
            let converted = convertMarkdownLine(
                line: line,
                inCodeBlock: &inCodeBlock,
                codeBlockLanguage: &codeBlockLanguage
            )
            processedLines.append(contentsOf: converted)
            let isBlock = wasInCodeBlock || inCodeBlock || isBlockLine(line)
            previousLine = isBlock ? .block : .text
        }

        // Close any open code block
        if inCodeBlock {
            processedLines.append("</code></pre>")
        }

        return processedLines.joined(separator: "\n")
    }

    private enum ConvertedLineKind {
        /// A line of paragraph text.
        case text
        /// A heading, raw HTML, or code: already ends its own line.
        case block
    }

    /// Headings and lines that start with raw HTML are blocks; everything else is
    /// paragraph text.
    private func isBlockLine(_ line: String) -> Bool {
        // Headings match convertMarkdownLine, which only recognises them unindented.
        line.hasPrefix("# ") || line.hasPrefix("## ") || line.hasPrefix("### ")
            || line.trimmingCharacters(in: .whitespaces).hasPrefix("<")
    }

    func wrapHTMLInDocument(body: String, colorScheme: ColorScheme) -> String {
        // Detect if we're in dark mode
        let isDarkMode = colorScheme == .dark

        let textColor = isDarkMode ? "#FFFFFF" : "#000000"
        let codeBgColor = isDarkMode ? "rgba(255,255,255,0.1)" : "rgba(0,0,0,0.05)"
        let tableBorderColor = isDarkMode ? "rgba(255,255,255,0.2)" : "rgba(0,0,0,0.1)"
        let tableHeaderBg = isDarkMode ? "rgba(255,255,255,0.1)" : "rgba(0,0,0,0.05)"

        let styles = htmlStyleBlock(
            textColor: textColor,
            codeBgColor: codeBgColor,
            tableBorderColor: tableBorderColor,
            tableHeaderBg: tableHeaderBg
        )

        // Use HTML fragment approach instead of full document to avoid document-level margins
        // Wrap in a div with inline styles - keep HTML compact to avoid whitespace rendering
        let divStyle = "font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; " +
            "font-size: 14px; line-height: 1.6; color: \(textColor); margin: 0; padding: 0;"
        return "<div style=\"\(divStyle)\"><style>\(styles)</style>\(body)</div>"
    }

    private func convertMarkdownLine(
        line: String,
        inCodeBlock: inout Bool,
        codeBlockLanguage: inout String
    ) -> [String] {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        // Check if line already contains HTML tags - preserve it as-is
        let hasHTMLTags = trimmed.contains("<") && trimmed.contains(">")

        let monoFont = "'SF Mono', Monaco, 'Courier New', monospace"

        if line.hasPrefix("```") {
            if inCodeBlock {
                inCodeBlock = false
                codeBlockLanguage = ""
                return ["</code></pre>"]
            }

            let language = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            codeBlockLanguage = language.isEmpty ? "" : " class=\"language-\(language)\""
            inCodeBlock = true
            let fontStyle = "font-family: \(monoFont); font-size: 13px;"
            let openTag = "<pre style=\"\(fontStyle)\">" +
                "<code\(codeBlockLanguage) style=\"\(fontStyle)\">"
            return [openTag]
        }

        // The detail view splits code blocks out before this runs and highlights them
        // with SwiftCodeHighlighter; this path only escapes them.
        if inCodeBlock {
            return [HTMLEscaping.escape(line)]
        }

        if hasHTMLTags {
            return [line]
        }

        if line.hasPrefix("# ") {
            let text = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            return ["<h1>\(text)</h1>"]
        }

        if line.hasPrefix("## ") {
            let text = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            return ["<h2>\(text)</h2>"]
        }

        if line.hasPrefix("### ") {
            let text = String(line.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            return ["<h3>\(text)</h3>"]
        }

        return [inlineMarkdownHTML(from: line)]
    }

    private func inlineMarkdownHTML(from line: String) -> String {
        var processedLine = line

        // Convert inline code (handle backticks) — use inline style because
        // NSAttributedString's HTML parser ignores <style> block selectors
        let inlineCodeStyle = "font-family: 'SF Mono', Monaco, 'Courier New', monospace; font-size: 13px;"
        processedLine = processedLine.replacingOccurrences(
            of: #"`([^`]+)`"#,
            with: "<code style=\"\(inlineCodeStyle)\">$1</code>",
            options: .regularExpression
        )

        // Convert bold
        processedLine = processedLine.replacingOccurrences(
            of: #"\*\*([^*]+)\*\*"#,
            with: "<strong>$1</strong>",
            options: .regularExpression
        )

        // Convert italic (but be careful not to match bold markers)
        processedLine = processedLine.replacingOccurrences(
            of: #"(?<!\*)\*([^*\n]+)\*(?!\*)"#,
            with: "<em>$1</em>",
            options: .regularExpression
        )

        return processedLine
    }

    private func htmlStyleBlock(
        textColor: String,
        codeBgColor: String,
        tableBorderColor: String,
        tableHeaderBg: String
    ) -> String {
        htmlStyleTemplate
            .replacingOccurrences(of: "__TEXT_COLOR__", with: textColor)
            .replacingOccurrences(of: "__CODE_BG_COLOR__", with: codeBgColor)
            .replacingOccurrences(of: "__TABLE_BORDER__", with: tableBorderColor)
            .replacingOccurrences(of: "__TABLE_HEADER_BG__", with: tableHeaderBg)
    }

    private var htmlStyleTemplate: String {
        """
        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
            font-size: 14px;
            line-height: 1.6;
            color: __TEXT_COLOR__;
            margin: 0;
            padding: 0;
        }
        h1 {
            font-size: 14px;
            font-weight: 600;
            margin-top: 0;
            margin-bottom: 16px;
            color: __TEXT_COLOR__;
        }
        h2 {
            font-size: 14px;
            font-weight: 600;
            margin-top: 24px;
            margin-bottom: 12px;
            color: __TEXT_COLOR__;
        }
        h3 {
            font-size: 13px;
            font-weight: 600;
            margin-top: 20px;
            margin-bottom: 10px;
            color: __TEXT_COLOR__;
        }
        code {
            font-family: 'SF Mono', Monaco, 'Courier New', monospace;
            background-color: __CODE_BG_COLOR__;
            padding: 2px 6px;
            border-radius: 3px;
            font-size: 13px;
            color: __TEXT_COLOR__;
        }
        pre {
            background-color: __CODE_BG_COLOR__;
            padding: 8px;
            border-radius: 6px;
            overflow-x: auto;
            margin: 8px 0;
        }
        pre code {
            background: none;
            padding: 0;
            color: __TEXT_COLOR__;
        }
        table {
            border-collapse: collapse;
            width: 100%;
            margin: 12px 0;
        }
        th, td {
            border: 1px solid __TABLE_BORDER__;
            padding: 8px 12px;
            text-align: left;
            color: __TEXT_COLOR__;
        }
        th {
            background-color: __TABLE_HEADER_BG__;
            font-weight: 600;
        }
        p {
            margin: 8px 0;
            color: __TEXT_COLOR__;
        }
        ul, ol {
            margin: 8px 0;
            padding-left: 20px;
            color: __TEXT_COLOR__;
        }
        li {
            margin: 4px 0;
            color: __TEXT_COLOR__;
        }
        strong {
            color: __TEXT_COLOR__;
        }
        em {
            color: __TEXT_COLOR__;
        }
        """
    }
}
