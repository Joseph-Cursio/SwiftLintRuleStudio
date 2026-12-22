//
//  UnsavedChangesTests.swift
//  SwiftLintRuleStudioCoreTests
//
//  Opening another workspace asks about the changes that aren't saved in this one
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct UnsavedChangesTests {
    /// What happened, in order: the questions, the saves and the failures shown.
    private final class Log {
        var events: [String] = []
    }

    private final class Holder: UnsavedChangeHolder {
        private(set) var unsavedChange: String?
        private let log: Log
        private let failure: (any Error)?
        private let prerequisite: Holder?

        init(_ change: String?, log: Log, failure: (any Error)? = nil, savedAfter prerequisite: Holder? = nil) {
            unsavedChange = change
            self.log = log
            self.failure = failure
            self.prerequisite = prerequisite
        }

        func edit(_ change: String) {
            unsavedChange = change
        }

        func saveUnsavedChange() throws {
            if let failure { throw failure }
            if prerequisite?.unsavedChange != nil { throw WorkspaceError.invalidPath }
            log.events.append("save \(unsavedChange ?? "nothing")")
            unsavedChange = nil
        }

        func discardUnsavedChange() {
            log.events.append("discard \(unsavedChange ?? "nothing")")
            unsavedChange = nil
        }
    }

    private let log = Log()
    private let manager = WorkspaceManager.createForTesting(testName: "UnsavedChanges-\(UUID().uuidString)")

    /// Opens a workspace, then another, answering `answer` if asked. Returns whether the second is open.
    private func switchWorkspace(
        holding holders: [Holder],
        answer: @escaping () -> UnsavedChanges.Answer
    ) throws -> Bool {
        let first = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        let second = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { [first, second].forEach(WorkspaceTestHelpers.cleanupWorkspace) }

        manager.unsavedChanges.ask = { [log] changes, workspace, departure in
            #expect(departure == .openingAnotherWorkspace)
            #expect(workspace.path == first)
            log.events.append("ask \(changes.joined(separator: ", "))")
            return answer()
        }
        manager.unsavedChanges.showFailure = { [log] error, _ in
            log.events.append("failed: \(error.localizedDescription)")
        }
        try manager.openWorkspace(at: first)
        holders.forEach { manager.unsavedChanges.watch($0) }
        try manager.openWorkspace(at: second)
        return manager.currentWorkspace?.path == second
    }

    @Test("the workspace opens once the changes are saved or discarded, and not when the user cancels", arguments: [
        (UnsavedChanges.Answer.save, ["ask one", "save one"], true),
        (.discard, ["ask one", "discard one"], true),
        (.cancel, ["ask one"], false),
    ])
    func answers(answer: UnsavedChanges.Answer, events: [String], opens: Bool) throws {
        let holders = [Holder("one", log: log), Holder(nil, log: log)]
        #expect(try switchWorkspace(holding: holders) { answer } == opens)
        #expect(log.events == events)
    }

    @Test("nothing is asked when everything is saved")
    func nothingUnsaved() throws {
        let holder = Holder(nil, log: log)
        #expect(try switchWorkspace(holding: [holder]) { .cancel })
        #expect(log.events.isEmpty)
    }

    @Test("a change that can't be saved keeps the workspace open, and says why")
    func failingSave() throws {
        let holder = Holder("one", log: log, failure: WorkspaceError.accessDenied)
        #expect(try !switchWorkspace(holding: [holder]) { .save })
        #expect(log.events == ["ask one", "failed: \(WorkspaceError.accessDenied.localizedDescription)"])
        #expect(holder.unsavedChange == "one")
    }

    @Test("a change to the whole configuration is saved before the others")
    func savedFirst() throws {
        let holders = [Holder("rule", log: log), Holder("preview", log: log)]
        let opened = try switchWorkspace(holding: [holders[0]]) { [manager] in
            manager.unsavedChanges.unwatch(holders[0])
            return .cancel
        }
        #expect(!opened)

        manager.unsavedChanges.watch(holders[0])
        manager.unsavedChanges.watch(holders[1], saved: .first)
        manager.unsavedChanges.ask = { _, _, _ in .save }
        #expect(manager.canQuit())
        #expect(log.events == ["ask rule", "save preview", "save rule"])
    }

    @Test("changes to one rule are saved after all others, whenever they were made")
    func savedInTurn() throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        try manager.openWorkspace(at: workspace)
        let holders = ["rule", "import", "other rule", "preview"].map { Holder($0, log: log) }
        for (holder, turn) in zip(holders, [UnsavedChanges.Turn.last, .second, .last, .first]) {
            manager.unsavedChanges.watch(holder, saved: turn)
        }
        manager.unsavedChanges.ask = { _, _, _ in .save }
        #expect(manager.canQuit())
        #expect(log.events == ["save preview", "save import", "save rule", "save other rule"])
    }

    @Test("a rule that can only be saved after another is, and one that can't doesn't stop the others")
    func savedInAnyOrder() throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        try manager.openWorkspace(at: workspace)
        let independent = Holder("independent", log: log)
        let dependent = Holder("dependent", log: log, savedAfter: independent)
        let failing = Holder("failing", log: log, failure: WorkspaceError.accessDenied)
        manager.unsavedChanges.watch(dependent, saved: .last)
        manager.unsavedChanges.watch(independent, saved: .last)
        manager.unsavedChanges.ask = { _, _, _ in .save }
        #expect(manager.canQuit())
        #expect(log.events == ["save independent", "save dependent"])

        manager.unsavedChanges.watch(failing, saved: .last)
        manager.unsavedChanges.watch(dependent, saved: .last)
        dependent.edit("dependent")
        #expect(!manager.canQuit())
        #expect(log.events.last == "save dependent")
        #expect(failing.unsavedChange == "failing")
    }

    @Test("another workspace opened while the question is up doesn't open")
    func openingDuringTheQuestion() throws {
        let third = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(third) }
        let holder = Holder("one", log: log)
        let opened = try switchWorkspace(holding: [holder]) { [manager] in
            try? manager.openWorkspace(at: third)
            #expect(manager.currentWorkspace?.path != third)
            return .cancel
        }
        #expect(!opened)
        #expect(log.events == ["ask one"])
    }

    @Test("a folder that can't be opened, or is open already, asks nothing")
    func noQuestionWithoutASwitch() throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        let holder = Holder("one", log: log)
        manager.unsavedChanges.ask = { [log] _, _, _ in
            log.events.append("ask")
            return .discard
        }
        try manager.openWorkspace(at: workspace)
        manager.unsavedChanges.watch(holder)

        try manager.openWorkspace(at: workspace)
        #expect(throws: WorkspaceError.self) {
            try manager.openWorkspace(at: workspace.appendingPathComponent("missing"))
        }
        #expect(log.events.isEmpty)
        #expect(holder.unsavedChange == "one")
    }

    @Test("quitting asks, and goes ahead unless the user cancels", arguments: [
        (UnsavedChanges.Answer.save, true), (.discard, true), (.cancel, false),
    ])
    func quitting(answer: UnsavedChanges.Answer, quits: Bool) throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        manager.unsavedChanges.ask = { [log] changes, _, departure in
            #expect(departure == .quitting)
            log.events.append("ask \(changes.joined(separator: ", "))")
            return answer
        }
        #expect(manager.canQuit())
        try manager.openWorkspace(at: workspace)
        #expect(manager.canQuit())
        let holder = Holder("one", log: log)
        manager.unsavedChanges.watch(holder)
        #expect(manager.canQuit() == quits)
        #expect(log.events.first == "ask one")
        #expect((holder.unsavedChange == nil) == quits)
    }

    @Test("a change that can't be saved keeps the app open, and says why")
    func failingSaveBeforeQuitting() throws {
        let workspace = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(workspace) }
        try manager.openWorkspace(at: workspace)
        let holder = Holder("one", log: log, failure: WorkspaceError.accessDenied)
        manager.unsavedChanges.watch(holder)
        manager.unsavedChanges.ask = { _, _, _ in .save }
        var failures: [UnsavedChanges.Departure] = []
        manager.unsavedChanges.showFailure = { failures.append($1) }
        #expect(!manager.canQuit())
        #expect(failures == [.quitting])
    }

    @Test("what is being typed counts as a change once the field hands it over")
    func editingIsFinishedFirst() throws {
        let holder = Holder(nil, log: log)
        let opened = try switchWorkspace(holding: [holder]) { .cancel }
        #expect(opened)
        manager.unsavedChanges.ask = { [log] changes, _, _ in
            log.events.append("ask \(changes.joined(separator: ", "))")
            return .cancel
        }
        manager.unsavedChanges.finishEditing = { holder.edit("typed") }
        #expect(!manager.canQuit())
        #expect(log.events == ["ask typed"])
    }

    @Test("a change outlasts its screen when it is kept, until it is saved")
    func keptChange() {
        let unsaved = manager.unsavedChanges
        weak var kept: Holder?
        do {
            let holder = Holder("one", log: log)
            kept = holder
            unsaved.watch(holder)
            unsaved.unwatch(holder, keepingChange: true)
        }
        #expect(unsaved.keptHolders.first === kept)
        #expect(kept?.unsavedChange == "one")

        kept?.discardUnsavedChange()
        #expect(!unsaved.contains { _ in true })
        unsaved.watch(Holder(nil, log: log))
        #expect(kept == nil)
    }

    @Test("a holder shown again is let go with its screen, and one without a change isn't kept")
    func notKept() {
        let unsaved = manager.unsavedChanges
        let holder = Holder("one", log: log)
        unsaved.watch(holder)
        unsaved.unwatch(holder, keepingChange: true)
        unsaved.watch(holder)
        #expect(unsaved.holders.count == 1)
        #expect(unsaved.keptHolders.isEmpty)
        holder.discardUnsavedChange()
        unsaved.unwatch(holder, keepingChange: true)
        #expect(unsaved.holders.isEmpty)
    }

    @Test("a holder on two screens is watched until both are gone")
    func twoScreens() {
        let unsaved = manager.unsavedChanges
        let holder = Holder("one", log: log)
        unsaved.watch(holder)
        unsaved.watch(holder)
        unsaved.unwatch(holder)
        #expect(unsaved.contains { $0 === holder })
        unsaved.unwatch(holder)
        #expect(unsaved.holders.isEmpty)
    }

    @Test("a holder counts as unsaved only while it has a change")
    func containsUnsaved() {
        let edited = Holder("Force Cast", log: log)
        let unedited = Holder(nil, log: log)
        manager.unsavedChanges.watch(edited)
        manager.unsavedChanges.watch(unedited)
        #expect(manager.unsavedChanges.contains { $0 === edited })
        #expect(!manager.unsavedChanges.contains { $0 === unedited })
        edited.discardUnsavedChange()
        #expect(!manager.unsavedChanges.contains { _ in true })
    }
}
