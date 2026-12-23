//
//  HTMLReportSnippetTests.swift
//  SwiftLintRuleStudioTests
//
//  The source lines the HTML report shows under each violation
//

import Foundation
import LintStudioCore
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
@Suite("HTML report code snippets")
final class HTMLReportSnippetTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("HTMLReportSnippetTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("Sources"),
            withIntermediateDirectories: true
        )
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ text: String, to path: String) throws {
        try text.write(to: folder.appendingPathComponent(path), atomically: true, encoding: .utf8)
    }

    /// The report on one violation, with the workspace open at `folder`.
    private func report(filePath: String, line: Int, includeCodeSnippets: Bool = true) -> String {
        let cacheManager = CacheManager.createForTesting()
        return HTMLReportGenerator.generate(
            options: HTMLReportOptions(
                violations: [
                    Violation(
                        ruleID: "line_length",
                        filePath: filePath,
                        line: line,
                        severity: .warning,
                        message: "Line too long",
                        detectedAt: Date(timeIntervalSince1970: 1_000_000)
                    ),
                ],
                workspaceName: "TestProject",
                workspaceFolder: folder,
                generatedAt: Date(timeIntervalSince1970: 1_000_000),
                includeSummary: false,
                includeDetailedList: true,
                includeCodeSnippets: includeCodeSnippets,
                includeRuleConfig: false,
                ruleRegistry: RuleRegistry(
                    swiftLintCLI: SwiftLintCLIActor(cacheManager: cacheManager),
                    cacheManager: cacheManager
                )
            )
        )
    }

    /// The snippet as a browser shows it.
    private func snippet(in html: String) -> String? {
        guard let start = html.range(of: "<pre class=\"snippet\">"),
              let end = html.range(of: "</pre>", range: start.upperBound..<html.endIndex) else {
            return nil
        }
        return html[start.upperBound..<end.lowerBound]
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    @Test("A path relative to the workspace, as analysis stores it, shows the lines around the violation")
    func relativePath() throws {
        try write("one\ntwo\nthree\nfour\nfive\nsix", to: "Sources/File.swift")

        #expect(snippet(in: report(filePath: "Sources/File.swift", line: 3)) == """
             2 | two
        >    3 | three
             4 | four
             5 | five
        """)
    }

    @Test("An absolute path, as for a file outside the workspace, is read as it is")
    func absolutePath() throws {
        try write("one\ntwo", to: "Sources/File.swift")
        let path = folder.appendingPathComponent("Sources/File.swift").path

        #expect(snippet(in: report(filePath: path, line: 1)) == ">    1 | one\n     2 | two")
    }

    @Test("The first and last lines of a file show only the lines there are")
    func firstAndLastLines() throws {
        try write("one\ntwo\nthree\nfour", to: "File.swift")

        #expect(snippet(in: report(filePath: "File.swift", line: 1)) == """
        >    1 | one
             2 | two
             3 | three
        """)
        #expect(snippet(in: report(filePath: "File.swift", line: 4)) == "     3 | three\n>    4 | four")
    }

    @Test("Windows line endings count as two lines each, as SwiftLint has them")
    func windowsLineEndings() throws {
        try write("one\r\ntwo\r\nthree", to: "File.swift")

        #expect(snippet(in: report(filePath: "File.swift", line: 3)) == """
             2 |\(" ")
        >    3 | two
             4 |\(" ")
             5 | three
        """)
    }

    @Test("Source is escaped, so it can't become part of the page")
    func escapesSource() throws {
        try write("let tag = \"<b>\"", to: "File.swift")

        let html = report(filePath: "File.swift", line: 1)
        #expect(html.contains("let tag = &quot;&lt;b&gt;&quot;"))
        #expect(!html.contains("<b>"))
    }

    @Test("The violation is still listed, with no snippet, when its line can't be read",
          arguments: [("Missing.swift", 1), ("File.swift", 2), ("File.swift", 0)])
    func unreadableLine(filePath: String, line: Int) throws {
        try write("one", to: "File.swift")
        let html = report(filePath: filePath, line: line)

        #expect(snippet(in: html) == nil)
        #expect(html.contains("Line too long"))
    }

    @Test("Snippets are left out when the option is off")
    func optionOff() throws {
        try write("one", to: "File.swift")

        #expect(snippet(in: report(filePath: "File.swift", line: 1, includeCodeSnippets: false)) == nil)
    }
}
