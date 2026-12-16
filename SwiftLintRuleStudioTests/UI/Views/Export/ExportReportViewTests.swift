//
//  ExportReportViewTests.swift
//  SwiftLintRuleStudioTests
//
//  ViewInspector smoke test for ExportReportView. The view reads
//  dependencies via @Environment and shows its format/options sections
//  at launch regardless of violation state; we mount it with a test
//  container and assert the section headers render.
//

@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

// Workaround type to bypass the Sendable check on `some View` when bouncing
// the hosted view across MainActor.run boundaries — same pattern other UI
// tests in this target use.
@MainActor
private struct ViewResult: @unchecked Sendable {
    let view: AnyView
}

@MainActor
struct ExportReportViewTests {
    @Test("ExportReportView renders Export Format / Include in Report / Output section headers")
    func testRendersSectionHeaders() async throws {
        let result: ViewResult = await MainActor.run {
            let container = DependencyContainer.createForTesting()
            let view = ExportReportView().environment(\.dependencies, container)
            return ViewResult(view: AnyView(view))
        }

        let (hasFormat, hasInclude, hasOutput) = try await MainActor.run {
            ViewHosting.expel()
            ViewHosting.host(view: result.view)
            defer { ViewHosting.expel() }
            let inspector = try result.view.inspect()
            return (
                (try? inspector.find(text: "Export Format")) != nil,
                (try? inspector.find(text: "Include in Report")) != nil,
                (try? inspector.find(text: "Output")) != nil
            )
        }

        #expect(hasFormat)
        #expect(hasInclude)
        #expect(hasOutput)
    }

    @Test("Every option to include something in an HTML report can be chosen")
    func everyOptionCanBeChosen() throws {
        let content = ExportReportContent(model: ExportReportModel(), savesToTypedPath: true)
        let toggles = try content.contentSection.inspect().findAll(ViewType.Toggle.self)

        #expect(toggles.count == 4)
        for toggle in toggles {
            #expect(!toggle.isDisabled())
        }
    }

    @Test("With a path in the form, Export needs one")
    func exportNeedsThePathInTheForm() throws {
        let model = ExportReportModel()
        model.violations = [Self.violation]
        let content = ExportReportContent(model: model, savesToTypedPath: true)

        #expect(try content.inspect().find(text: "Save to").string() == "Save to")
        #expect(try exportButton(in: content, titled: "Export").isDisabled())

        model.outputPath = "/tmp/report.html"
        #expect(try !exportButton(in: content, titled: "Export").isDisabled())
    }

    @Test("Without a path in the form, Export asks where to save")
    func exportAsksWhereToSave() throws {
        let model = ExportReportModel()
        let content = ExportReportContent(model: model, savesToTypedPath: false)

        #expect(throws: (any Error).self) { try content.inspect().find(text: "Save to") }
        #expect(throws: (any Error).self) { try content.inspect().find(button: "Browse...") }
        #expect(try exportButton(in: content, titled: "Export...").isDisabled())

        model.violations = [Self.violation]
        #expect(try !exportButton(in: content, titled: "Export...").isDisabled())
    }

    private static let violation = Violation(
        ruleID: "line_length",
        filePath: "File.swift",
        line: 1,
        severity: .warning,
        message: "Line too long"
    )

    private func exportButton(
        in content: ExportReportContent,
        titled title: String
    ) throws -> InspectableView<ViewType.Button> {
        try content.inspect().find(button: title)
    }
}
