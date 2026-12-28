//
//  TemplateLibraryViewTests.swift
//  SwiftLintRuleStudioTests
//
//  ViewInspector tests for TemplateLibraryView: what it shows before a template is picked, and
//  that its button only puts the change under review.
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

@MainActor
struct TemplateLibraryViewTests {
    private func shows(_ text: String, in view: TemplateLibraryView) -> Bool {
        (try? view.inspect().find(text: text)) != nil
    }

    @Test("TemplateLibraryView renders the filters, every template and an empty-detail placeholder")
    func testRendersFilterAndEmptyPlaceholder() {
        let view = TemplateLibraryView(templateManager: ConfigurationTemplateManager(), configPath: nil)
        #expect(shows("All Projects", in: view))
        #expect(shows("All Styles", in: view))
        #expect(!shows("tvOS App", in: view), "there is no template for it")
        for template in BuiltInTemplates.all {
            #expect(shows(template.name, in: view))
        }
        #expect(shows("Choose a template to see its details", in: view))
    }

    @Test("Apply This Template… previews the change and writes nothing")
    func testApplyPreviews() throws {
        let yaml = "disabled_rules:\n  - force_cast\n"
        let configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: yaml)
        defer { RuleDetailViewModelTestHelpers.cleanupTempFile(configPath) }
        let model = TemplateLibraryViewModel(templateManager: ConfigurationTemplateManager(), configPath: configPath)
        model.selection = BuiltInTemplates.packageBalanced.id
        let view = TemplateLibraryView(viewModel: model)

        try view.inspect().find(button: "Apply This Template…").tap()
        #expect(model.diff != nil)
        #expect(try String(contentsOf: configPath, encoding: .utf8) == yaml)
    }

    @Test("Without a project the button isn't offered")
    func testNoApplyWithoutProject() {
        let model = TemplateLibraryViewModel(templateManager: ConfigurationTemplateManager(), configPath: nil)
        model.selection = BuiltInTemplates.packageBalanced.id
        let view = TemplateLibraryView(viewModel: model)
        #expect(shows("About Balanced Style", in: view))
        #expect((try? view.inspect().find(button: "Apply This Template…")) == nil)
    }
}
