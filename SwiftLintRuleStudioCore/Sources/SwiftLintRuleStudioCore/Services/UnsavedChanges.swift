//
//  UnsavedChanges.swift
//  SwiftLintRuleStudio
//
//  Changes made for the open workspace, asked about before another one takes its place
//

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

/// The changes a screen holds for the open workspace. ``WorkspaceManager/openWorkspace(at:)`` asks about them
/// before it opens another, since a change saved later would go to a workspace that isn't open any more.
@MainActor
public final class UnsavedChanges {
    public enum Answer: Sendable {
        case save, discard, cancel
    }

    private struct Watched {
        weak var holder: (any UnsavedChangeHolder)?
    }

    /// Asks the user about these changes to this workspace. Until the app sets it, nobody can be asked, and
    /// the changes go.
    public var ask: (_ changes: [String], _ workspace: Workspace) -> Answer = { _, _ in .discard }
    /// Tells the user why a change couldn't be saved. The workspace stays open then.
    public var showFailure: (any Error) -> Void = { _ in }

    private var watched: [Watched] = []
    private var isAsking = false

    /// Those still there, in the order they are saved.
    var holders: [any UnsavedChangeHolder] {
        watched.compactMap(\.holder)
    }

    /// Whether a holder that `matches` has a change that isn't saved.
    public func contains(where matches: (any UnsavedChangeHolder) -> Bool) -> Bool {
        holders.contains { $0.unsavedChange != nil && matches($0) }
    }

    /// Asks about the change `holder` has from now on. One that replaces the whole configuration is
    /// `savedFirst`, or it would undo what the others save.
    public func watch(_ holder: any UnsavedChangeHolder, savedFirst: Bool = false) {
        unwatch(holder)
        watched.insert(Watched(holder: holder), at: savedFirst ? 0 : watched.count)
    }

    /// Stops asking about `holder`, once its screen is gone.
    public func unwatch(_ holder: any UnsavedChangeHolder) {
        watched.removeAll { $0.holder == nil || $0.holder === holder }
    }

    /// Whether another workspace can take the place of `workspace`: nothing is unsaved, or the user has
    /// saved it or let it go.
    func canLeave(_ workspace: Workspace) -> Bool {
        // The question is on screen, and the workspace it is about has to stay until it is answered.
        guard !isAsking else { return false }
        let unsaved = holders.filter { $0.unsavedChange != nil }
        guard !unsaved.isEmpty else { return true }

        isAsking = true
        defer { isAsking = false }
        switch ask(unsaved.compactMap(\.unsavedChange), workspace) {
        case .cancel:
            return false

        case .discard:
            unsaved.forEach { $0.discardUnsavedChange() }
            return true

        case .save:
            do {
                try unsaved.forEach { try $0.saveUnsavedChange() }
                return true
            } catch {
                showFailure(error)
                return false
            }
        }
    }
}
