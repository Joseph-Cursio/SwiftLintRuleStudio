//
//  SwiftLintRuleStudioUITests+CustomRules.swift
//  SwiftLintRuleStudioUITests
//
//  A workspace with a custom rule named like one of SwiftLint's own shows the banner about it until it is dismissed.
//

import XCTest

extension SwiftLintRuleStudioUITests {
    @MainActor
    func testCustomRuleNameBannerCanBeDismissed() throws {
        let config = """
        custom_rules:
          force_cast:
            regex: "print"

        """
        let app = launchApp(skipOnboarding: true, createWorkspace: true, swiftLintYML: config)
        let window = waitForMainWindow(in: app)
        XCTAssertTrue(window.exists, "No main window")

        // It waits for SwiftLint's rules to load.
        let banner = window.descendants(matching: .any).matching(identifier: "CustomRuleNameBanner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "A custom rule named force_cast should raise the banner")

        window.buttons.matching(identifier: "CustomRuleNameDismissButton").firstMatch.click()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "Dismiss should clear the banner")
    }
}
