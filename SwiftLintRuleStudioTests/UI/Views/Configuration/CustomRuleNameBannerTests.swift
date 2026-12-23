//
//  CustomRuleNameBannerTests.swift
//  SwiftLintRuleStudioTests
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing
import ViewInspector

@MainActor
struct CustomRuleNameBannerTests {
    @Test("the banner names every rule, in the singular or the plural", arguments: [
        (["force_cast"], "Your custom rule force_cast has the same name"),
        (["force_cast", "todo"], "Your custom rules force_cast and todo have the same names"),
    ])
    func testMessage(names: [String], expected: String) throws {
        let banner = CustomRuleNameBanner(conflicts: names.map(CustomRuleConflict.init(ruleIdentifier:))) {
            // Not dismissed here.
        }
        let texts = try banner.inspect().findAll(ViewType.Text.self).map { try $0.string() }
        #expect(texts.contains { $0.hasPrefix(expected) }, "\(texts)")
    }

    @Test("Dismiss dismisses")
    func testDismiss() throws {
        var dismissals = 0
        let banner = CustomRuleNameBanner(conflicts: [CustomRuleConflict(ruleIdentifier: "force_cast")]) {
            dismissals += 1
        }
        try banner.inspect().find(button: "Dismiss").tap()
        #expect(dismissals == 1)
    }
}
