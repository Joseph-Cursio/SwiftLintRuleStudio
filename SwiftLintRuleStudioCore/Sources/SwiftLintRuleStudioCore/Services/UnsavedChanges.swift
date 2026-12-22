//
//  UnsavedChanges.swift
//  SwiftLintRuleStudio
//
//  Changes made for the open workspace, asked about before another one takes its place or the app quits
//

import Observation

/// Holds a change to the open workspace's configuration that may not be saved yet.
@MainActor
public protocol UnsavedChangeHolder: AnyObject {
    /// What the change is to, for a list of them: "Force Cast". `nil` when there is nothing to save.
    var unsavedChange: String? { get }

    /// Writes the change to the configuration it was made for.
    func saveUnsavedChange() throws
    /// Lets the change go.
    func discardUnsavedChange()
}

/// The changes made for the open workspace and not saved yet. ``WorkspaceManager/openWorkspace(at:)`` asks about
/// them before it opens another, since a change saved later would go to a workspace that isn't open any more,
/// and ``WorkspaceManager/canQuit()`` before the app quits.
@MainActor
@Observable
public final class UnsavedChanges {
    public enum Answer: Sendable {
        case save, discard, cancel
    }

    /// What the changes would be lost to.
    public enum Departure: Sendable {
        case openingAnotherWorkspace, quitting
    }

    /// When a change is saved, as a later one is made on top of what the earlier ones wrote.
    public enum Turn: Int, Sendable {
        /// It was previewed as a whole configuration, and would undo what others had saved.
        case first
        case second
        /// It is to one rule, whatever the rest of the configuration has become.
        case last
    }

    private struct Watched {
        weak var holder: (any UnsavedChangeHolder)?
        let turn: Turn
        /// How many screens show it: two windows can show the same one.
        var screens = 1
        /// The holder again, once no screen shows it and its change is kept.
        var kept: (any UnsavedChangeHolder)?
    }

    /// Asks the user about these changes to this workspace. Until the app sets it, nobody can be asked, and
    /// the changes go.
    @ObservationIgnored public var ask: (_ changes: [String], _ workspace: Workspace, _ departure: Departure) -> Answer
        = { _, _, _ in .discard }
    /// Tells the user why a change couldn't be saved. The workspace stays open then.
    @ObservationIgnored public var showFailure: (_ error: any Error, _ departure: Departure) -> Void = { _, _ in }
    /// Has a field that is being typed in hand over its text, which isn't a change until then.
    @ObservationIgnored public var finishEditing: () -> Void = {}

    private var watched: [Watched] = []
    @ObservationIgnored private var isAsking = false

    /// Those still there, in the order they are saved.
    public var holders: [any UnsavedChangeHolder] {
        watched.compactMap(\.holder)
    }

    /// Those no screen shows, which are here for the change they have.
    public var keptHolders: [any UnsavedChangeHolder] {
        watched.compactMap(\.kept)
    }

    /// Whether a holder that `matches` has a change that isn't saved.
    public func contains(where matches: (any UnsavedChangeHolder) -> Bool) -> Bool {
        holders.contains { $0.unsavedChange != nil && matches($0) }
    }

    /// Asks about the change `holder` has from now on, as a screen shows it.
    public func watch(_ holder: any UnsavedChangeHolder, saved turn: Turn = .second) {
        removeFinished()
        if let index = watched.firstIndex(where: { $0.holder === holder }) {
            watched[index].screens += 1
            watched[index].kept = nil
        } else {
            // The newest of those that go first is the first.
            let index = turn == .first ? 0 : watched.firstIndex { $0.turn.rawValue > turn.rawValue }
            watched.insert(Watched(holder: holder, turn: turn), at: index ?? watched.count)
        }
    }

    /// Stops asking about `holder`, once the last screen that shows it is gone. With `keepingChange`, a change
    /// it still has is kept, and asked about, until it is saved or let go.
    public func unwatch(_ holder: any UnsavedChangeHolder, keepingChange: Bool = false) {
        guard let index = watched.firstIndex(where: { $0.holder === holder }) else { return }
        watched[index].screens -= 1
        guard watched[index].screens == 0 else { return }
        if keepingChange, holder.unsavedChange != nil {
            watched[index].kept = holder
        } else {
            watched.remove(at: index)
        }
    }

    /// Lets go of those that are gone, or were only here for a change they don't have any more.
    private func removeFinished() {
        watched.removeAll { $0.holder == nil || ($0.kept != nil && $0.kept?.unsavedChange == nil) }
    }

    /// Whether the user can leave `workspace`: nothing is unsaved, or they have saved it or let it go.
    func canLeave(_ workspace: Workspace, for departure: Departure) -> Bool {
        // The question is on screen, and the workspace it is about has to stay until it is answered.
        guard !isAsking else { return false }
        finishEditing()
        let unsaved = watched.filter { $0.holder?.unsavedChange != nil }
        guard !unsaved.isEmpty else { return true }

        isAsking = true
        defer { isAsking = false }
        switch ask(unsaved.compactMap(\.holder?.unsavedChange), workspace, departure) {
        case .cancel:
            return false

        case .discard:
            unsaved.forEach { $0.holder?.discardUnsavedChange() }
            return true

        case .save:
            do {
                try unsaved.filter { $0.turn != .last }.forEach { try $0.holder?.saveUnsavedChange() }
                try saveInAnyOrder(unsaved.filter { $0.turn == .last }.compactMap(\.holder))
                return true
            } catch {
                showFailure(error, departure)
                return false
            }
        }
    }

    /// Saves changes that can depend on each other: with `only_rules`, its last rule can only be turned off once
    /// another is on. Those that fail are tried again for as long as others are saved.
    private func saveInAnyOrder(_ holders: [any UnsavedChangeHolder]) throws {
        var failures: [(holder: any UnsavedChangeHolder, error: any Error)] = []
        for holder in holders {
            do {
                try holder.saveUnsavedChange()
            } catch {
                failures.append((holder, error))
            }
        }
        guard let first = failures.first else { return }
        guard failures.count < holders.count else { throw first.error }
        try saveInAnyOrder(failures.map(\.holder))
    }
}
