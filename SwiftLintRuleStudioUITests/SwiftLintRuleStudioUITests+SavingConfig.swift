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

    static let withoutForceCast = """
    disabled_rules:
      - force_cast

    """

    /// Turns on one opt-in rule, and leaves out the project's `disabled_rules`.
    private static let importedConfig = """
    opt_in_rules:
      - empty_count

    """

    func wait(for element: XCUIElement, toMatch format: String, timeout: TimeInterval = 10) -> Bool {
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
        // Cancel leaves the change as it was, and the next preview saves it.
        let preview = window.sheets.firstMatch
        XCTAssertTrue(preview.buttons["Cancel"].waitForExistence(timeout: 5), "Save should show the change first")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(preview.waitForNonExistence(timeout: 5), "Cancel should close the preview")
        XCTAssertTrue(save.isEnabled, "The change should still be there to save")
        save.click()
        saveThePreviewedChange(in: app, window)

        // The backup is the file as it was, and restoring it shows the change first.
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
        let restore = preview.buttons["Restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "Restoring should show the change first")
        app.typeKey(.return, modifierFlags: .command)

        XCTAssertTrue(
            text(in: window, "Backups (2)").waitForExistence(timeout: 10),
            "Restoring should back up the version it replaces"
        )
        XCTAssertTrue(
            wait(for: openForceCast(in: window), toMatch: "value == 1"),
            "force_cast should be on again in the restored file"
        )
    }

    // MARK: - Opening another workspace

    /// Opens `folder` with File > Open Workspace.
    func open(_ folder: URL, in app: XCUIApplication) {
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

    /// A folder the app can open, with this configuration.
    func makeWorkspace(_ configuration: String = withoutForceCast) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Other-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try "let value = 1\n".write(to: folder.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8)
        try configuration.write(
            to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        return folder
    }

    @MainActor
    func testOpeningAnotherWorkspaceAsksAboutUnsavedChanges() throws {
        let second = try makeWorkspace()
        let third = try makeWorkspace()
        guard let (app, window) = launchAppWithSidebar(swiftLintYML: Self.projectConfig) else {
            XCTFail("No main window"); return
        }
        let toggle = openForceCast(in: window)
        XCTAssertTrue(wait(for: toggle, toMatch: "value == 1"), "force_cast is on until it's turned off")
        toggle.click()
        let save = findElement(in: window, identifier: "RuleDetailSaveButton")
        XCTAssertTrue(wait(for: save, toMatch: "enabled == true"), "Turning the rule off should offer Save")

        // Cancel leaves the workspace open, and the change as it was.
        open(second, in: app)
        let question = app.dialogs.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10), "The app should ask about the change")
        question.buttons["Cancel"].click()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "Cancel should close the question")
        XCTAssertTrue(save.isEnabled, "The change should still be there to save")

        // Don't Save opens the other one. The rule is off there too, but with nothing to save.
        open(second, in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 10), "The app should ask again")
        question.buttons["Don't Save"].click()
        XCTAssertTrue(wait(for: save, toMatch: "enabled == false"), "Nothing should be unsaved there")
        XCTAssertTrue(wait(for: toggle, toMatch: "value == 0"), "The pane should show the other workspace's setting")

        // Save writes the change to the workspace it was made in, and not to the next one.
        toggle.click()
        XCTAssertTrue(wait(for: save, toMatch: "enabled == true"), "Turning the rule on should offer Save")
        open(third, in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 10), "The app should ask about this change too")
        question.buttons["Save"].click()
        XCTAssertTrue(wait(for: save, toMatch: "enabled == false"), "The change should be saved")
        XCTAssertTrue(wait(for: toggle, toMatch: "value == 0"), "The rule should be off in the third workspace")
        let saved = try configuration(of: second)
        XCTAssertFalse(saved.contains("disabled_rules"), "The rule should be on in the second workspace: \(saved)")
        XCTAssertEqual(try configuration(of: third), Self.withoutForceCast, "The third shouldn't have changed")
    }

    func configuration(of folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(".swiftlint.yml"), encoding: .utf8)
    }

    // MARK: - Leaving a rule, and quitting

    /// Types over the setting that is 100, without pressing Return, and selects another rule.
    @MainActor
    func testEditsAreKeptForEachRuleAndQuittingAsks() throws {
        let folder = try makeWorkspace("line_length:\n  warning: 100\n")
        guard let (app, window) = launchAppWithSidebar(swiftLintYML: Self.projectConfig) else {
            XCTFail("No main window"); return
        }
        open(folder, in: app)
        findElement(in: window, identifier: "SidebarRulesLink").click()
        let search = window.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 8), "Rules should have a search field")
        let rules = window.outlines.element(boundBy: 1)
        let allRules = rules.cells.count
        search.click()
        search.typeText("_length")
        waitForCellCountChange(rules, from: allRules)
        let lineLength = text(in: rules, "line_length")
        XCTAssertTrue(lineLength.waitForExistence(timeout: 8), "The list should show line_length")
        lineLength.click()
        let setting = window.textFields.matching(NSPredicate(format: "value == '100'")).firstMatch
        XCTAssertTrue(setting.waitForExistence(timeout: 10), "The pane should show the file's setting")
        setting.doubleClick()
        app.typeText("90")

        // The other rule has nothing to save. The list marks the first one, whose edit is still there.
        text(in: rules, "file_length").click()
        let mark = text(in: rules, "Unsaved changes")
        XCTAssertTrue(mark.waitForExistence(timeout: 5), "The list should mark the edited rule")
        let save = findElement(in: window, identifier: "RuleDetailSaveButton")
        XCTAssertTrue(wait(for: save, toMatch: "enabled == false"), "The other rule has nothing to save")
        lineLength.click()
        let edited = window.textFields.matching(NSPredicate(format: "value == '90'")).firstMatch
        XCTAssertTrue(edited.waitForExistence(timeout: 5), "The edit should still be there")
        XCTAssertTrue(wait(for: save, toMatch: "enabled == true"), "The edit should be there to save")

        // Quitting asks from another screen too.
        findElement(in: window, identifier: "SidebarDashboardLink").click()
        app.typeKey("q", modifierFlags: .command)
        let question = app.dialogs.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Quitting should ask about the change")
        question.buttons["Cancel"].click()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "Cancel should close the question")
        XCTAssertEqual(try configuration(of: folder), "line_length:\n  warning: 100\n", "Nothing is saved yet")

        // What is still being typed counts.
        findElement(in: window, identifier: "SidebarRulesLink").click()
        XCTAssertTrue(edited.waitForExistence(timeout: 10), "The edit should outlast the other screen")
        edited.doubleClick()
        app.typeText("80")
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Quitting should ask again")
        question.buttons["Save"].click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "The app should quit once the change is saved")
        let saved = try configuration(of: folder)
        XCTAssertTrue(saved.contains("warning: 80"), "The change should be saved: \(saved)")
    }

    // MARK: - Editing the file in another app

    @MainActor
    func testRulesFollowTheFileEditedInAnotherApp() throws {
        let folder = try makeWorkspace("# Nothing yet\n")
        guard let (app, window) = launchAppWithSidebar(swiftLintYML: Self.projectConfig) else {
            XCTFail("No main window"); return
        }
        open(folder, in: app)
        let toggle = openForceCast(in: window)
        XCTAssertTrue(wait(for: toggle, toMatch: "value == 1"), "force_cast is on until it's turned off")

        // Finder stands in for the editor.
        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "Another app should be in front")
        try Self.withoutForceCast.write(
            to: folder.appendingPathComponent(".swiftlint.yml"), atomically: true, encoding: .utf8
        )
        app.activate()
        XCTAssertTrue(wait(for: toggle, toMatch: "value == 0"), "The open rule should show as off")
        let save = findElement(in: window, identifier: "RuleDetailSaveButton")
        XCTAssertFalse(save.isEnabled, "There should be nothing to save")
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
