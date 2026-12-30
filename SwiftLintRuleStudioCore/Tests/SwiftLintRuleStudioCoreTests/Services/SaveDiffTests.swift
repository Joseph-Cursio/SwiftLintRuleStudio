//
//  SaveDiffTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  What a preview shows is what a save writes, comments included (issues #149 and #388)
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

struct SaveDiffTests {
    private typealias Engine = YAMLConfigurationEngine

    /// Makes `change` to a file with this text, and gives what a preview shows of it and the text a save writes.
    private func previewed(
        _ yaml: String?,
        _ change: (inout Engine.YAMLConfig) -> Void
    ) throws -> (diff: Engine.ConfigDiff, saved: String) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SaveDiff-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try yaml?.write(to: file, atomically: true, encoding: .utf8)
        let current = try Engine.loadConfig(at: file)
        var proposed = current
        change(&proposed)
        let diff = Engine.diff(from: current, to: proposed, savedTo: file)
        let saved = try Engine.save(
            proposed, to: file, backups: ConfigBackupStore(root: folder.appendingPathComponent("Backups"))
        )
        return (diff, saved)
    }

    @Test("Both sides have the comments and the layout, and a comment that goes shows")
    func showsComments() throws {
        let yaml = """
            disabled_rules: [todo] # until May

            line_length:
              # Agreed in May
              warning: 120 # for wide screens
              # Nobody reads this far
              error: 200

            """
        let (diff, saved) = try previewed(yaml) { config in
            config.rules["line_length"] = RuleConfiguration(enabled: true, parameters: ["warning": AnyCodable(140)])
        }
        #expect(diff.before == yaml)
        #expect(diff.after == saved)
        #expect(diff.after == """
            disabled_rules: [todo] # until May

            line_length:
              # Agreed in May
              warning: 140 # for wide screens

            """)
        #expect(diff.modifiedRules == ["line_length"])
        #expect(diff.changes?.settingsChanged.map(\.ruleId) == ["line_length"])
    }

    @Test("A rule turned off takes its settings along, and the preview shows them going")
    func showsSettingsOfRuleTurnedOff() throws {
        let yaml = "# Ours\nline_length:\n  warning: 120 # agreed\n"
        let (diff, saved) = try previewed(yaml) { config in
            try? config.turnOffRules(["line_length"]) { _ in .standard }
        }
        #expect(diff.before == yaml)
        #expect(diff.after == saved)
        #expect(diff.after == "disabled_rules:\n  - line_length\n")
    }

    @Test("No file yet is an empty text")
    func missingFile() throws {
        let (diff, saved) = try previewed(nil) { $0.disabledRules = ["todo"] }
        #expect(diff.before.isEmpty)
        #expect(diff.after == saved)
    }

    @Test("A line break at the end of the file is no change on its own", arguments: ["todo: error", "todo: error\n"])
    func lineBreakAtTheEnd(yaml: String) throws {
        let (diff, _) = try previewed(yaml) { _ in }
        #expect(diff.before == yaml)
        #expect(diff.after == yaml)
        #expect(!diff.hasChanges)
    }

    /// The app reads `force_cast: false` as off, but SwiftLint can't read it, and runs the rule. So a save that
    /// takes the line out changes the file and not what is checked, with the rule catalog or without.
    @Test("The summary goes by what SwiftLint reads, though the text has more")
    func summaryLeavesOutWhatSwiftLintIgnores() throws {
        let (diff, _) = try previewed("reporter: json\nforce_cast: false\n") { $0.rules["force_cast"] = nil }
        let rule = Rule(
            id: "force_cast", name: "Force Cast", description: "", category: .lint, isOptIn: false, isEnabled: true
        )
        #expect(diff.after == "reporter: json\n")
        #expect(diff.changes?.isEmpty == true)
        #expect(diff.knowing([rule]).changes?.isEmpty == true)
        #expect(diff.knowing([rule]).knowing([rule]).changes?.isEmpty == true)
    }

    // MARK: - Windows line endings

    @Test("A file with Windows line endings keeps them, its comments and its blank lines")
    func windowsLineEndings() throws {
        let yaml = "# Ours\r\ndisabled_rules:\r\n  - todo # why\r\n\r\nline_length:\r\n  warning: 120 # agreed\r\n"
        let (diff, saved) = try previewed(yaml) {
            $0.rules["line_length"] = RuleConfiguration(enabled: true, parameters: ["warning": AnyCodable(140)])
        }
        #expect(diff.before == yaml)
        #expect(diff.after == saved)
        #expect(saved == yaml.replacingOccurrences(of: "120", with: "140"))
    }

    @Test("So does one that can only be written anew")
    func windowsLineEndingsWrittenAnew() throws {
        let yaml = "{\r\n# Ours\r\nreporter: json,\r\n# Theirs\r\nstrict: true}\r\n"
        let (diff, saved) = try previewed(yaml) { $0.reporter = "xcode" }
        #expect(diff.after == saved)
        #expect(saved == "# Ours\r\nreporter: xcode\r\n# Theirs\r\nstrict: true\r\n")
    }

    @Test("Saving such a file as it is changes nothing", arguments: ["", "\r\n"])
    func windowsLineEndingsUntouched(end: String) throws {
        let yaml = "# Ours\r\n\r\nreporter: json # for Xcode" + end
        let (diff, _) = try previewed(yaml) { _ in }
        #expect(diff.before == yaml)
        #expect(diff.after == yaml)
    }

    // MARK: - The comment at the end of a line

    @Test("The comment after an alias stays when the setting gets a value of its own")
    func commentAfterAlias() throws {
        let (diff, saved) = try previewed("shared: &off [todo, colon]\ndisabled_rules: *off # for now\n") {
            $0.disabledRules = ["todo"]
        }
        #expect(diff.after == saved)
        #expect(saved == "shared: &off [todo, colon]\ndisabled_rules: # for now\n  - todo\n")
    }

    @Test("The comment at the end of a line is told from a # in its value", arguments: [
        ("warning: 120 # agreed", " # agreed"),
        ("warning: 120\t#agreed", "\t#agreed"),
        ("warning: 120   # a # b", "   # a # b"),
        ("severity: error", ""),
        ("name: a#b", ""),
        ("name: a#b # c", " # c"),
        ("name: \"a # b\"", ""),
        ("name: \"a # b\" # c", " # c"),
        ("name: 'it''s # x' # c \"d", " # c \"d"),
        ("line_length: # for wide screens", " # for wide screens"),
        ("todo: {severity: error} # c", " # c"),
        ("todo: {severity: error, # c", ""),
        ("name: \"a # b", ""),
        ("disabled_rules: *shared # agreed", " # agreed"),
        ("disabled_rules: *shared", ""),
        ("disabled_rules: *shared#1 # agreed", " # agreed"),
        ("# only a comment", ""),
        ("", ""),
    ])
    func endComment(line: String, comment: String) {
        #expect(LayoutPreservingEdit.endComment(of: line) == comment)
    }

    /// Yams breaks a long text over several lines, where a comment would be part of it.
    @Test("A comment that would end up in a long text goes, and the rest of the file stays")
    func longText() throws {
        let long = String(repeating: "word: # ", count: 40)
        let (diff, saved) = try previewed("# Ours\nreporter: json # for Xcode\nexcluded: [Pods] # theirs\n") {
            $0.reporter = long
        }
        #expect(diff.after == saved)
        #expect(saved.hasPrefix("# Ours\n"))
        #expect(saved.hasSuffix("excluded: [Pods] # theirs\n"))
        #expect(try Engine.parse(saved).reporter == long)
    }

    // MARK: - Restoring

    private func restoring(_ backup: String, over current: String?) throws -> Engine.ConfigDiff {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Restoring-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try current?.write(to: file, atomically: true, encoding: .utf8)
        let kept = folder.appendingPathComponent("kept.backup")
        try backup.write(to: kept, atomically: true, encoding: .utf8)
        let service = ConfigVersionHistoryService(backups: ConfigBackupStore(root: folder))
        return try service.diffRestoring(
            ConfigBackup(id: "kept", path: kept, timestamp: .now, fileSize: 0), over: file
        )
    }

    @Test("Restoring a backup shows both texts, and what SwiftLint checks differently")
    func restoringABackup() throws {
        let diff = try restoring("todo: error # ours\n", over: "disabled_rules: [todo]\n")
        #expect(diff.before == "disabled_rules: [todo]\n")
        #expect(diff.after == "todo: error # ours\n")
        #expect(diff.changes?.turnedOn == ["todo"])
    }

    @Test("Restoring over a file that can't be read still shows both texts, and Copy for PR says that they differ")
    func restoringOverABrokenFile() throws {
        let diff = try restoring("todo: error\n", over: "disabled_rules: [unclosed\n")
        #expect(diff.before == "disabled_rules: [unclosed\n")
        #expect(diff.after == "todo: error\n")
        #expect(diff.changes == nil)
        let comment = PRCommentGenerator().generateMarkdown(from: diff)
        #expect(!comment.contains("No changes"))
        #expect(comment.contains("The text of the configuration differs"))
    }

    @Test("Restoring where the file is gone shows what SwiftLint checks differently from its defaults")
    func restoringAMissingFile() throws {
        let diff = try restoring("disabled_rules: [todo] # ours\n", over: nil)
        #expect(diff.before.isEmpty)
        #expect(diff.after == "disabled_rules: [todo] # ours\n")
        #expect(diff.changes?.turnedOff == ["todo"])
    }
}
