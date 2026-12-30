//
//  RuleAuditSelectionTests.swift
//  SwiftLintRuleStudioTests
//
//  Enabling the rules checked in Rule Audit, together
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct RuleAuditSelectionTests {
    private static let rules = ["todo", "force_try", "force_cast"].map {
        RuleAuditViewTests.disabledRule(id: $0, name: $0)
    }

    private static func model(selecting selected: Set<String>) -> RuleAuditModel {
        RuleAuditModel(
            auditEntries: rules.map { RuleAuditEntry(rule: $0, impactResult: nil, isCurrentlyEnabled: false) },
            selectedRules: selected
        )
    }

    @Test("The checked rules are previewed and enabled together, in one save, and the others stay off")
    func enablesTheCheckedRules() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Selected-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        let before = "disabled_rules:\n  - todo # until May\n  - force_try\n  - force_cast # legacy\n"
        try before.write(to: file, atomically: true, encoding: .utf8)

        let model = Self.model(selecting: ["todo", "force_try"])
        try model.preview.show {
            try RuleAuditView.prepareEnabling(
                model.selectedRules, configPath: file, rules: Self.rules, onEnabled: model.markEnabled
            )
        }
        let after = "disabled_rules:\n  - force_cast # legacy\n"
        #expect(model.preview.diff?.before == before)
        #expect(model.preview.diff?.after == after)

        try model.preview.save()
        #expect(try String(contentsOf: file, encoding: .utf8) == after)
        #expect(ConfigBackupStore.standard.storedBackups(for: file).count == 1)
        #expect(model.auditEntries.map(\.isCurrentlyEnabled) == [true, true, false])
        #expect(model.selectedRules.isEmpty)
    }

    @Test("A rule that a child_config turns off is named, also when the other checked rule is on already")
    func refusedBesideOneThatIsOn() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Refused-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent(".swiftlint.yml")
        try "child_config: child.yml\n".write(to: file, atomically: true, encoding: .utf8)
        try "disabled_rules: [force_cast]\n".write(
            to: folder.appendingPathComponent("child.yml"), atomically: true, encoding: .utf8
        )

        let model = Self.model(selecting: ["todo", "force_cast"])
        try model.preview.show {
            try RuleAuditView.prepareEnabling(
                model.selectedRules, configPath: file, rules: Self.rules, onEnabled: model.markEnabled
            )
        }
        let note = try #require(model.preview.note)
        #expect(note.contains("child_config"))
        #expect(note.contains("the other rules on already"))
        #expect(!model.preview.isNeeded)
        #expect(model.selectedRules == ["force_cast"], "it is still off")
    }

    // Pressing it is a UI test, `testEnablingCheckedRulesTogether`: ViewInspector's taps don't get the workspace.
    @Test("The button is there only while rules are checked, beside their number", arguments: [
        ([], nil), (["todo"], "1 rule selected"), (["todo", "force_try"], "2 rules selected"),
    ] as [(Set<String>, String?)])
    func shownWithASelection(selected: Set<String>, count: String?) throws {
        let screen = try RuleAuditContent(model: Self.model(selecting: selected))
            .environment(\.dependencies, DependencyContainer.createForTesting())
            .inspect()
        #expect(((try? screen.find(button: "Enable Selected")) != nil) == (count != nil))
        if let count { #expect((try? screen.find(text: count)) != nil) }
    }
}
