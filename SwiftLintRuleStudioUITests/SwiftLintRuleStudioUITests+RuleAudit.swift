//
//  SwiftLintRuleStudioUITests+RuleAudit.swift
//  SwiftLintRuleStudioUITests
//
//  Rule Audit, and enabling the rules checked in it, in one previewed save.
//

import XCTest

extension SwiftLintRuleStudioUITests {

    /// Leaves off three rules and those that need the compiler's log, so the audit is short.
    private static let almostEverythingOn = """
    opt_in_rules:
      - all
    disabled_rules:
      - todo # until May
      - force_cast
      - force_try # legacy

    """

    /// Clicks the checkbox at the start of the rule's row. The row is one element, so it can't be found by itself.
    @MainActor
    private func check(_ rule: String, in window: XCUIElement) {
        let row = window.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", rule))
            .firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The audit should list \(rule)")
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 10, dy: 0)).click()
    }

    @MainActor
    func testEnablingCheckedRulesTogether() throws {
        let folder = try makeWorkspace(Self.almostEverythingOn)
        guard let (app, window) = launchAppWithSidebar() else {
            XCTFail("No main window"); return
        }
        open(folder, in: app)
        findElement(in: window, identifier: "SidebarRuleAuditLink").click()
        let run = window.buttons["RunAuditButton"].firstMatch
        XCTAssertTrue(wait(for: run, toMatch: "enabled == true"), "The project should be there to audit")
        run.click()
        XCTAssertTrue(
            window.buttons["EnableAllSafeRulesButton"].firstMatch.waitForExistence(timeout: 120),
            "The audit should finish"
        )

        let enable = window.buttons["EnableSelectedRulesButton"].firstMatch
        XCTAssertFalse(enable.exists, "Nothing is checked yet")
        check("todo", in: window)
        XCTAssertTrue(text(in: window, "1 rule selected").waitForExistence(timeout: 5), "The rule should be checked")
        check("force_cast", in: window)
        XCTAssertTrue(text(in: window, "2 rules selected").waitForExistence(timeout: 5), "Both should be checked")

        // Cancel keeps them checked, and the file as it was.
        enable.click()
        let preview = window.sheets.firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "Enabling should show the change first")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(preview.waitForNonExistence(timeout: 5), "Cancel should close the preview")
        XCTAssertTrue(text(in: window, "2 rules selected").exists, "They should still be checked")
        XCTAssertEqual(try configuration(of: folder), Self.almostEverythingOn, "Nothing should be saved")

        enable.click()
        XCTAssertTrue(preview.buttons["Save Changes"].waitForExistence(timeout: 5), "The preview should offer Save")
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(enable.waitForNonExistence(timeout: 10), "Nothing should be left checked")
        XCTAssertEqual(
            try configuration(of: folder),
            "opt_in_rules:\n  - all\ndisabled_rules:\n  - force_try # legacy\n",
            "Just the checked rules should be on"
        )
    }
}
