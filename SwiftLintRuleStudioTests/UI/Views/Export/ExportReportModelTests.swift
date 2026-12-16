//
//  ExportReportModelTests.swift
//  SwiftLintRuleStudioTests
//

import LintStudioUI
@testable import SwiftLintRuleStudio
import Testing

@MainActor
struct ExportReportModelTests {
    @Test("Choosing a format gives the path its extension", arguments: [
        ("/tmp/report.html", ExportFormat.json, "/tmp/report.json"),
        ("/tmp/report.html", .csv, "/tmp/report.csv"),
        ("/tmp/report.HTML", .json, "/tmp/report.json"),
        ("/tmp/v1.2/my.app.html", .csv, "/tmp/v1.2/my.app.csv"),
    ])
    func pathFollowsFormat(path: String, format: ExportFormat, expected: String) {
        let model = ExportReportModel()
        model.outputPath = path

        model.selectedFormat = format

        #expect(model.outputPath == expected)
    }

    @Test("Going back to HTML brings its extension back")
    func pathFollowsFormatBack() {
        let model = ExportReportModel()
        model.outputPath = "/tmp/report.html"

        model.selectedFormat = .csv
        model.selectedFormat = .html

        #expect(model.outputPath == "/tmp/report.html")
    }

    @Test(
        "A path that doesn't end in a report format's extension is left alone",
        arguments: ["", "/tmp/report", "/tmp/report.txt", "/tmp/html", "/tmp/site.html/report"]
    )
    func otherPathsStay(path: String) {
        let model = ExportReportModel()
        model.outputPath = path

        model.selectedFormat = .json

        #expect(model.outputPath == path)
    }
}
