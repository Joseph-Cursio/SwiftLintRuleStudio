//
//  SwiftLintRuleStudioUITests+SavingConfig.swift
//  SwiftLintRuleStudioUITests
//
//  The ways a person changes the project's `.swiftlint.yml`: turning a rule off, restoring the
//  version before, and importing another config. Each is checked by what the app reads back
//  from the file.
//

import XCTest

extension SwiftLintRuleStudioUITests {

    private static let projectConfig = """
    # Agreed with the team
    disabled_rules:
      - todo

    """

    /// Turns on one opt-in rule, and leaves out the project's `disabled_rules`.
    private static let importedConfig = """
    opt_in_rules:
      - empty_count

    """

    private func wait(for element: XCUIElement, toMatch format: String, timeout: TimeInterval = 10) -> Bool {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: element)
        return XCTWaiter.wait(for: [matches], timeout: timeout) == .completed
    }

    // MARK: - Saving and restoring

    /// Opens Rules, finds force_cast and returns its Enable switch, read from the file just now.
    private func openForceCast(in window: XCUIElement) -> XCUIElement {
        findElement(in: window, identifier: "SidebarRulesLink").click()
        XCTAssertTrue(
            window.buttons["RuleBrowserClearFiltersButton"].firstMatch.waitForExistence(timeout: 8),
            "Rules should be showing"
        )
        let rules = window.outlines.element(boundBy: 1)
        let allRules = rules.cells.count
        let search = window.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 8), "Rules should have a search field")
        if search.value as? String != "force_cast" {
            search.click()
            search.typeText("force_cast")
            waitForCellCountChange(rules, from: allRules)
        }
        let row = text(in: rules, "force_cast")
        XCTAssertTrue(row.waitForExistence(timeout: 8), "The list should show force_cast")
        row.click()

        let toggle = findElement(in: window, identifier: "RuleDetailEnableToggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 8), "Rule Detail should show the Enable switch")
        return toggle
    }

    @MainActor
    func testTurningARuleOffIsSavedAndCanBeRestored() throws {
        guard let (app, window) = launchAppWithSidebar(swiftLintYML: Self.projectConfig) else {
            XCTFail("No main window"); return
        }

        // Turn it off and save.
        let toggle = openForceCast(in: window)
        XCTAssertTrue(wait(for: toggle, toMatch: "value == 1"), "force_cast is on until it's turned off")
        let save = findElement(in: window, identifier: "RuleDetailSaveButton")
        XCTAssertFalse(save.isEnabled, "There's nothing to save yet")
        toggle.click()
        XCTAssertTrue(wait(for: save, toMatch: "enabled == true"), "Turning the rule off should offer Save")
        save.click()
        let saved = app.buttons["OK"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "The app should say that it saved")
        saved.click()

        // The backup is the file as it was, and restoring it is confirmed first.
        findElement(in: window, identifier: "SidebarVersionHistoryLink").click()
        XCTAssertTrue(text(in: window, "Backups (1)").waitForExistence(timeout: 10), "The save should leave a backup")
        XCTAssertTrue(
            wait(for: openForceCast(in: window), toMatch: "value == 0"),
            "force_cast should still be off when its settings are read again"
        )
        findElement(in: window, identifier: "SidebarVersionHistoryLink").click()
        let backup = window.outlines.element(boundBy: 1).cells.element(boundBy: 1)
        XCTAssertTrue(backup.waitForExistence(timeout: 10), "The backup should be below the current version")
        backup.rightClick()
        app.menuItems["Restore This Version"].firstMatch.click()
        let restore = app.buttons["Restore"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "Restoring should ask first")
        restore.click()

        XCTAssertTrue(
            text(in: window, "Backups (2)").waitForExistence(timeout: 10),
            "Restoring should back up the version it replaces"
        )
        XCTAssertTrue(
            wait(for: openForceCast(in: window), toMatch: "value == 1"),
            "force_cast should be on again in the restored file"
        )
    }

    // MARK: - Importing

    private func fetch(in window: XCUIElement) {
        window.buttons["Fetch"].firstMatch.click()
        XCTAssertTrue(
            text(in: window, "Fetched Configuration").waitForExistence(timeout: 10),
            "Fetch should show a preview"
        )
    }

    @MainActor
    func testImportPreviewFollowsTheModeAndMergeIsApplied() throws {
        let launched = launchAppWithSidebar(swiftLintYML: Self.projectConfig, importYML: Self.importedConfig)
        guard let (_, window) = launched else {
            XCTFail("No main window"); return
        }
        findElement(in: window, identifier: "SidebarImportConfigLink").click()

        let field = window.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "Import should ask for a URL")
        field.click()
        field.typeText("https://example.com/.swiftlint.yml")
        fetch(in: window)

        // Merge keeps todo off. Replace drops disabled_rules, so todo comes on too.
        let merge = window.radioButtons["Merge (imported rules override conflicts)"].firstMatch
        let replace = window.radioButtons["Replace (replace entire config)"].firstMatch
        let onlyTheImports = text(in: window, "1 rule(s) turned on")
        let todoToo = text(in: window, "2 rule(s) turned on")
        XCTAssertTrue(onlyTheImports.waitForExistence(timeout: 8), "Merge, chosen at first, should turn on one rule")
        replace.click()
        XCTAssertTrue(todoToo.waitForExistence(timeout: 8), "Replace should turn on two")
        XCTAssertFalse(onlyTheImports.exists, "Merge's count should go when Replace is chosen")
        merge.click()
        XCTAssertTrue(onlyTheImports.waitForExistence(timeout: 8), "Merge's count should come back with it")

        window.buttons["Apply Import"].firstMatch.click()
        XCTAssertTrue(
            text(in: window, "Configuration imported successfully!").waitForExistence(timeout: 10),
            "The app should say that it imported the config"
        )

        // Fetched again, the same import has nothing left to add, and todo is still off.
        fetch(in: window)
        XCTAssertTrue(
            text(in: window, "Changes from Current Config").waitForNonExistence(timeout: 5),
            "The file should have the import's rule already"
        )
        replace.click()
        XCTAssertTrue(onlyTheImports.waitForExistence(timeout: 8), "The file should have kept disabled_rules")
    }
}
