//
//  SwiftLintRuleStudioUITests+ConfigMap.swift
//  SwiftLintRuleStudioUITests
//
//  Issue #255 end to end: the Config Map knows the kinds of the rules the app loaded from SwiftLint.
//

import XCTest

extension SwiftLintRuleStudioUITests {

    /// `empty_count` is an opt-in rule, and only has settings here.
    private static let settingsAlone = """
    empty_count: error
    analyzer_rules:
      - all

    """

    @MainActor
    func testConfigMapKnowsWhichRulesAreOptIn() throws {
        let (_, window) = try XCTUnwrap(launchAppWithSidebar(swiftLintYML: Self.settingsAlone))
        findElement(in: window, identifier: "SidebarConfigMapLink").click()

        // Until the rules have loaded, it shows as "error".
        XCTAssertTrue(
            element(in: window, marked: "off (not opted in)").waitForExistence(timeout: 30),
            "An opt-in rule that no list turns on should show as off"
        )
        XCTAssertTrue(
            element(in: window, marked: "unused_import").waitForExistence(timeout: 5),
            "all in analyzer_rules should show each analyzer rule"
        )
    }
}
