//
//  SwiftLintRuleStudioUITests+Analyzing.swift
//  SwiftLintRuleStudioUITests
//
//  SwiftLint runs by itself when a project is opened and after each change to its configuration, so the counts on
//  every screen are of the rules as they are now.
//

import XCTest

extension SwiftLintRuleStudioUITests {

    /// Leaves `empty_count`, which the project's code breaks once, off.
    private static let withoutEmptyCount = """
    disabled_rules:
      - todo

    """

    /// Opens a project whose code breaks `empty_count` once, with File > Open Workspace.
    private func openProjectBreakingEmptyCount(in app: XCUIApplication) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Counted-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try "let isEmpty = [1].count == 0\n"
            .write(to: folder.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try Self.withoutEmptyCount
            .write(to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8)

        app.typeKey("o", modifierFlags: .command)
        let panel = app.sheets.firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "Open Workspace should ask for a folder")
        app.typeKey("g", modifierFlags: [.command, .shift])
        let path = app.textFields["PathTextField"].firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 10), "The panel should take a path")
        path.typeText(folder.path + "\r")
        XCTAssertTrue(path.waitForNonExistence(timeout: 10), "The panel should go to the folder")
        panel.buttons["Open"].firstMatch.click()
    }

    @MainActor
    func testTurningARuleOnCountsItsViolations() throws {
        guard let (app, window) = launchAppWithSidebar() else {
            XCTFail("No main window"); return
        }
        try openProjectBreakingEmptyCount(in: app)
        // An analysis from before the change.
        findElement(in: window, identifier: "SidebarViolationsLink").click()
        XCTAssertTrue(text(in: window, "No Violations").waitForExistence(timeout: 30), "The project should be clean")

        findElement(in: window, identifier: "SidebarRulesLink").click()
        let search = window.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 8), "Rules should have a search field")
        search.click()
        search.typeText("empty_count")
        let row = text(in: window.outlines.element(boundBy: 1), "empty_count")
        XCTAssertTrue(row.waitForExistence(timeout: 8), "The list should show empty_count")
        row.click()
        XCTAssertTrue(text(in: window, "violations").waitForExistence(timeout: 10), "The rule should have a count")

        findElement(in: window, identifier: "RuleDetailEnableToggle").click()
        let save = findElement(in: window, identifier: "RuleDetailSaveButton")
        XCTAssertTrue(save.waitForExistence(timeout: 5) && save.isEnabled, "Turning the rule on should offer Save")
        save.click()
        let saved = app.buttons["OK"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "The app should say that it saved")
        saved.click()

        // One is "violation", none is "violations".
        XCTAssertTrue(
            text(in: window, "violation").waitForExistence(timeout: 20),
            "Rule Detail should count the violation of the rule that was just turned on"
        )
    }
}
