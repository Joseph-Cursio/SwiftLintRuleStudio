//
//  RuleDetailUnsavedEditsTests.swift
//  SwiftLintRuleStudioTests
//
//  A rule's unsaved edits, when the configuration has changed since it was read
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
final class RuleDetailUnsavedEditsTests {
    private let configPath: URL
    private let rule = Rule(
        id: "line_length", name: "Line Length", description: "", category: .metrics, isOptIn: false,
        parameters: [
            RuleParameter(name: "warning", type: .integer, defaultValue: AnyCodable(120), description: nil),
            RuleParameter(name: "error", type: .integer, defaultValue: AnyCodable(200), description: nil),
        ],
        isEnabled: true
    )

    init() throws {
        configPath = try RuleDetailViewModelTestHelpers.createTempConfigFile(content: "line_length:\n  warning: 100\n")
    }

    deinit {
        try? FileManager.default.removeItem(at: configPath.deletingLastPathComponent())
    }

    private func write(_ yaml: String) throws {
        try yaml.write(to: configPath, atomically: true, encoding: .utf8)
    }

    private func savedConfig() throws -> YAMLConfigurationEngine.YAMLConfig {
        try YAMLConfigurationEngine.loadConfig(at: configPath)
    }

    private func savedParameters() throws -> [String: AnyCodable]? {
        try savedConfig().rules["line_length"]?.parameters
    }

    /// A pane's model that has read the file.
    private func loadedPane() throws -> RuleDetailViewModel {
        let pane = RuleDetailViewModel(rule: rule, yamlEngine: YAMLConfigurationEngine(configPath: configPath))
        try pane.loadConfiguration()
        return pane
    }

    // MARK: - Changes the app isn't told about

    @Test("saving keeps what another program changed in the rule's settings since they were read")
    func saveKeepsOutsideChanges() throws {
        let pane = try loadedPane()
        pane.updateParameter("error", value: AnyCodable(150))
        try write("line_length:\n  severity: error\n  warning: 80\n")
        #expect(pane.generateDiff()?.after.contains("warning: 80") == true)
        #expect(pane.pendingChanges != nil)

        try pane.saveConfiguration()
        #expect(try savedParameters() == ["warning": AnyCodable(80), "error": AnyCodable(150)])
        #expect(try savedConfig().rules["line_length"]?.severity == .error)
    }

    @Test("a quoted number in the file isn't shown, so the same number without quotes is an edit")
    func quotedNumber() throws {
        try write("line_length:\n  warning: '90'\n")
        let pane = try loadedPane()
        #expect(pane.pendingChanges == nil)
        pane.updateParameter("warning", value: AnyCodable(90))
        #expect(pane.pendingChanges != nil)

        try pane.saveConfiguration()
        #expect(try savedParameters()?["warning"]?.value as? Int == 90)
        #expect(pane.pendingChanges == nil)
    }

    @Test("a setting changed and then changed back to its default is an edit only if the file overrides it")
    func changedBackToTheDefault() throws {
        try write("{}\n")
        let pane = try loadedPane()
        pane.updateParameter("warning", value: AnyCodable(90))
        #expect(pane.pendingChanges != nil)
        pane.updateParameter("warning", value: AnyCodable(120))
        #expect(pane.pendingChanges == nil)

        try write("line_length:\n  warning: 100\n  error: 150\n")
        try pane.loadConfiguration()
        pane.updateParameter("warning", value: AnyCodable(120))
        #expect(pane.pendingChanges != nil)
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["error": AnyCodable(150)])
    }

    @Test("a new warning level keeps the error level the pane shows, whatever the file has for it by then", arguments: [
        ("{}\n", "{}\n", ["warning": 90, "error": 200]),
        ("{}\n", "line_length:\n  error: 150\n", ["warning": 90, "error": 150]),
        ("line_length:\n  warning: 100\n  error: 200\n", "line_length:\n  warning: 100\n  error: 200\n",
         ["warning": 90, "error": 200]),
        ("line_length:\n  warning: 100\n", "line_length:\n  warning: 100\n", ["warning": 90]),
        ("line_length: 100\n", "line_length:\n  warning: 100\n  error: 150\n", ["warning": 90, "error": 150]),
        ("line_length:\n  error: 150\n", "line_length:\n  warning: 80\n", ["warning": 90]),
    ])
    func newWarningLevel(read: String, laterFile: String, saved: [String: Int]) throws {
        try write(read)
        let pane = try loadedPane()
        pane.updateParameter("warning", value: AnyCodable(90))
        try write(laterFile)
        try pane.saveConfiguration()
        #expect(try savedParameters() == saved.mapValues(AnyCodable.init))

        try pane.loadConfiguration()
        #expect(pane.pendingChanges == nil)
    }

    @Test("turning the error level off is an edit, and so is turning it on")
    func errorLevel() throws {
        let pane = try loadedPane()
        #expect(pane.pendingChanges == nil)
        #expect(!RuleParameterValues(values: pane.parameterValues).hasErrorLevel)

        func setHasErrorLevel(_ hasLevel: Bool) {
            var values = RuleParameterValues(values: pane.parameterValues)
            values.setHasErrorLevel(hasLevel)
            pane.parameterValues = values.values
        }
        setHasErrorLevel(true)
        #expect(pane.pendingChanges != nil)
        setHasErrorLevel(false)
        #expect(pane.pendingChanges == nil)
        setHasErrorLevel(true)
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["warning": AnyCodable(100), "error": AnyCodable(200)])

        setHasErrorLevel(false)
        #expect(pane.pendingChanges != nil)
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["warning": AnyCodable(100)])
    }

    @Test("a setting reset in the pane is reset in the file, whatever else changed there")
    func saveResetsASetting() throws {
        let pane = try loadedPane()
        pane.parameterValues.removeValue(forKey: "warning")
        try write("line_length:\n  warning: 80\n  error: 150\n")
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["error": AnyCodable(150)])
    }

    @Test("an edit the file already has is no longer an edit")
    func sameChangeIsNoEdit() throws {
        let pane = try loadedPane()
        pane.updateParameter("warning", value: AnyCodable(90))
        pane.updateEnabled(false)
        try write("disabled_rules: [line_length]\n")
        try pane.loadConfiguration()
        #expect(!pane.isEnabled)
        #expect(pane.pendingChanges == nil)
        #expect(pane.parameterValues.isEmpty)
    }

    @Test("settings edited while a rule was on for a moment aren't said to be saved")
    func settingsOfARuleLeftOff() throws {
        try write("disabled_rules: [line_length]\n")
        let pane = try loadedPane()
        pane.updateEnabled(true)
        pane.updateParameter("warning", value: AnyCodable(90))
        pane.updateEnabled(false)
        #expect(throws: RuleConfigurationError.self) { try pane.saveConfiguration() }
        #expect(pane.saveError?.localizedDescription.hasPrefix("Line Length is off in this configuration") == true)
        pane.cancelChanges()
        #expect(pane.pendingChanges == nil)
    }

    // MARK: - A file that can't be read

    private static let unreadable = "disabled_rules: [line_length\n"

    @Test("edits outlast a file that can't be read, and are saved once it can")
    func editsOutlastUnreadableFile() throws {
        let pane = try loadedPane()
        // Its default, so it would be no edit beside the defaults.
        pane.updateParameter("warning", value: AnyCodable(120))
        try write(Self.unreadable)
        #expect(throws: (any Error).self) { try pane.saveConfiguration() }
        #expect(throws: (any Error).self) { try pane.loadConfiguration() }
        #expect(pane.pendingChanges != nil)

        try write("line_length:\n  warning: 80\n  error: 150\n")
        try pane.saveConfiguration()
        #expect(try savedParameters() == ["error": AnyCodable(150)])
    }

    @Test("discarding edits when the file can't be read shows the defaults SwiftLint goes by")
    func discardWithUnreadableFile() throws {
        let pane = try loadedPane()
        pane.updateParameter("warning", value: AnyCodable(90))
        pane.updateEnabled(false)
        try write(Self.unreadable)
        pane.cancelChanges()
        #expect(pane.pendingChanges == nil)
        #expect(pane.isEnabled)
        #expect(pane.parameterValues.isEmpty)
    }

    @Test("a pane opened on a file that can't be read shows the defaults SwiftLint goes by")
    func unreadableFileShowsDefaults() throws {
        try write(Self.unreadable)
        // As it was in the last workspace.
        var lastState = rule
        lastState.isEnabled = false
        let pane = RuleDetailViewModel(rule: lastState, yamlEngine: YAMLConfigurationEngine(configPath: configPath))
        #expect(throws: (any Error).self) { try pane.loadConfiguration() }
        #expect(pane.isEnabled)
        #expect(pane.pendingChanges == nil)
    }
}
