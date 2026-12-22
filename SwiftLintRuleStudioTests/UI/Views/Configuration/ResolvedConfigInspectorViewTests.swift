//
//  ResolvedConfigInspectorViewTests.swift
//  SwiftLintRuleStudioTests
//
//  ViewInspector tests for ResolvedConfigInspectorView — the resolved-config
//  detail pane (layer chain, attributed rule rows, notices).
//

@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct ResolvedConfigInspectorViewTests {
    private func texts(_ view: some View) throws -> [String] {
        ViewHosting.expel()
        ViewHosting.host(view: view)
        defer { ViewHosting.expel() }
        return try view.inspect()
            .findAll(ViewType.Text.self)
            .compactMap { try? $0.string() }
    }

    @Test("renders the layer chain, attributed rule rows, and excluded notice")
    func testRendersResolvedContent() throws {
        let display = ResolvedConfigDisplay(
            targetLabel: "Tests",
            layerChainLabels: ["root", "Tests"],
            ruleRows: [
                ResolvedRuleRow(id: "force_unwrapping", state: "off (disabled)", setBy: "Tests", detail: nil),
                ResolvedRuleRow(id: "line_length", state: "configured", setBy: "Legacy", detail: "overrides root"),
            ],
            onlyRulesNotice: nil,
            excludedNotice: "excluded (root): Generated",
            inheritsNotice: nil,
            skippedNotice: nil,
            unreadNotice: nil,
            ignoredRootNotice: nil,
            unknownRulesNotice: nil
        )

        let rendered = try texts(ResolvedConfigInspectorView(display: display))

        #expect(rendered.contains("Tests"))
        #expect(rendered.contains("Layer chain: root ▸ Tests"))
        #expect(rendered.contains("force_unwrapping"))
        #expect(rendered.contains("off (disabled)"))
        #expect(rendered.contains("overrides root"))
        #expect(rendered.contains("excluded (root): Generated"))
        // Column headers confirm the rule table rendered.
        #expect(rendered.contains("Set by"))
    }

    @Test("renders the inherits notice and empty-rules copy")
    func testInheritsAndNoChanges() throws {
        let display = ResolvedConfigDisplay(
            targetLabel: "Sources/Feature",
            layerChainLabels: ["root"],
            ruleRows: [],
            onlyRulesNotice: nil,
            excludedNotice: nil,
            inheritsNotice: "No config in this folder — it inherits from root.",
            skippedNotice: nil,
            unreadNotice: nil,
            ignoredRootNotice: nil,
            unknownRulesNotice: nil
        )

        let rendered = try texts(ResolvedConfigInspectorView(display: display))

        #expect(rendered.contains("No config in this folder — it inherits from root."))
        #expect(rendered.contains("No rule changes from the SwiftLint defaults in this folder."))
    }

    @Test("renders the notice naming the nested configs that don't apply")
    func testSkippedNotice() throws {
        let notice = "Sub's config doesn't apply here — SwiftLint applies only the root config and "
            + "the nearest nested config, Deeper."
        let display = ResolvedConfigDisplay(
            targetLabel: "Sub/Deeper",
            layerChainLabels: ["root", "Deeper"],
            ruleRows: [],
            onlyRulesNotice: nil,
            excludedNotice: nil,
            inheritsNotice: nil,
            skippedNotice: notice,
            unreadNotice: nil,
            ignoredRootNotice: nil,
            unknownRulesNotice: nil
        )

        let rendered = try texts(ResolvedConfigInspectorView(display: display))

        #expect(rendered.contains("Layer chain: root ▸ Deeper"))
        #expect(rendered.contains(notice))
    }

    @Test("renders the notice naming a pulled-in config it can't read")
    func testUnreadNotice() throws {
        let notice = "https://example.com/strict.yml isn't shown: SwiftLint fetches it the next time it lints here."
        let display = ResolvedConfigDisplay(
            targetLabel: "root",
            layerChainLabels: ["root", "https://example.com/strict.yml"],
            ruleRows: [],
            onlyRulesNotice: nil,
            excludedNotice: nil,
            inheritsNotice: nil,
            skippedNotice: nil,
            unreadNotice: notice,
            ignoredRootNotice: nil,
            unknownRulesNotice: nil
        )

        let rendered = try texts(ResolvedConfigInspectorView(display: display))

        #expect(rendered.contains("Layer chain: root ▸ https://example.com/strict.yml"))
        #expect(rendered.contains(notice))
    }

    @Test("renders the notice that SwiftLint's rules aren't loaded")
    func testUnknownRulesNotice() throws {
        let notice = "SwiftLint's rules aren't loaded."
        let display = ResolvedConfigDisplay(
            targetLabel: "root",
            layerChainLabels: ["root"],
            ruleRows: [],
            onlyRulesNotice: nil,
            excludedNotice: nil,
            inheritsNotice: nil,
            skippedNotice: nil,
            unreadNotice: nil,
            ignoredRootNotice: nil,
            unknownRulesNotice: notice
        )

        let rendered = try texts(ResolvedConfigInspectorView(display: display))
        #expect(rendered.contains(notice))
        #expect(!rendered.contains("No rule changes from the SwiftLint defaults in this folder."))
    }

    @Test("renders the notice that SwiftLint ignores the root config and those it pulls in")
    func testIgnoredRootNotice() throws {
        let notice = "SwiftLint can't read ../base.yml, so it ignores the root config."
        let display = ResolvedConfigDisplay(
            targetLabel: "root",
            layerChainLabels: ["../base.yml (not in effect)", "root (not in effect)"],
            ruleRows: [],
            onlyRulesNotice: nil,
            excludedNotice: nil,
            inheritsNotice: nil,
            skippedNotice: nil,
            unreadNotice: nil,
            ignoredRootNotice: notice,
            unknownRulesNotice: nil
        )

        let rendered = try texts(ResolvedConfigInspectorView(display: display))

        #expect(rendered.contains("Layer chain: ../base.yml (not in effect) ▸ root (not in effect)"))
        #expect(rendered.contains(notice))
    }
}
