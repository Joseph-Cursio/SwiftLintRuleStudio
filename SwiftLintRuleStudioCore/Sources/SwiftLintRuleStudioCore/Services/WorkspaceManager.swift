//
//  WorkspaceManager.swift
//  SwiftLintRuleStudio
//
//  Service for managing workspace selection and recent workspaces
//

import Foundation
import Observation
import SwiftLintCLISeam

// MARK: - Errors

public enum WorkspaceError: LocalizedError, Sendable {
    case notADirectory
    case invalidPath
    case accessDenied
    case notASwiftProject(directory: String)

    public var errorDescription: String? {
        switch self {
        case .notADirectory:
            return "The selected path is not a directory. Please select a folder containing your Swift project."

        case .invalidPath:
            return "The selected path is invalid or no longer exists."

        case .accessDenied:
            return "Access to the selected directory was denied. Please check file permissions."

        case .notASwiftProject(let directory):
            return """
            The selected folder "\(directory)" does not appear to be a valid Swift project workspace.

            A valid Swift workspace should contain:
            • Swift source files (.swift)
            • An Xcode project (.xcodeproj) or workspace (.xcworkspace)
            • A Package.swift file (for Swift Package Manager projects)

            Please select a directory that contains your Swift project files.
            """
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .notASwiftProject:
            return "Select a directory containing Swift source files, an Xcode project, or a Package.swift file."

        case .notADirectory:
            return "Make sure you're selecting a folder, not a file."

        case .accessDenied:
            return "Check that you have read permissions for the selected directory."

        case .invalidPath:
            return "The path may have been moved or deleted. Please select a different directory."
        }
    }
}

/// Service for managing workspace selection and history
@MainActor
@Observable
public class WorkspaceManager {

    // MARK: - Properties

    /// The currently active workspace
    public var currentWorkspace: Workspace?
    /// List of recently opened workspaces
    public var recentWorkspaces: [Workspace] = []
    /// Whether the current workspace is missing a `.swiftlint.yml` config file
    public var configFileMissing: Bool = false
    /// What is wrong with the rule lists in the current workspace's `.swiftlint.yml`, if
    /// anything. Refreshed by `checkConfigRuleLists()`.
    public var configRuleListsProblem: ConfigRuleListsProblem?
    /// Why SwiftLint ignores the current workspace's `.swiftlint.yml` and the configs it pulls in, or only those, for a
    /// reason the app can't repair, if it does. Refreshed by `checkConfigRuleLists()`.
    public internal(set) var ignoredConfigProblem: RootConfigurationProblem?
    /// The names of the custom rules SwiftLint can use, of the current workspace's `.swiftlint.yml` and the configs
    /// it pulls in. Refreshed by `checkConfigRuleLists()`.
    var configCustomRuleIds: Set<String> = []
    /// The names the user dismissed the warning about, by the workspace's id. See ``dismiss(_:)``.
    var dismissedCustomRuleNames: [String: [String]] = [:]

    /// The remote configs SwiftLint couldn't fetch, which the analyzer finds out.
    public let remoteConfigFetches = RemoteConfigFetches()
    /// What the backend's SwiftLint makes of configs that name each other. ``DependencyContainer`` sets it.
    var mutualReferences = MutualReferences.usedOnSomeRuns

    /// The changes ``openWorkspace(at:)`` and ``canQuit()`` ask about before they leave the open workspace.
    public let unsavedChanges = UnsavedChanges()

    /// Called once a workspace is open, also for one that already was. ``AutomaticAnalysis`` sets it.
    @ObservationIgnored var workspaceOpened: () -> Void = { /* Nobody to tell yet. */ }

    /// UserDefaults key for persisting recent workspaces
    public let recentWorkspacesKey = "SwiftLintRuleStudio.recentWorkspaces"
    /// Maximum number of recent workspaces to persist
    public let maxRecentWorkspaces = 10
    /// UserDefaults key for the id of each folder that was ever opened, by its path
    public let workspaceIDsKey = "SwiftLintRuleStudio.workspaceIDs"
    /// The UserDefaults instance used for persistence
    public let userDefaults: UserDefaults

    /// Optional security-scoped bookmark store. Injected by the sandboxed target
    /// so folders can be reopened across launches; `nil` in the non-sandboxed
    /// target, where plain paths suffice.
    private let bookmarkStore: (any SecurityScopedBookmarkStoring)?
    /// Where the workspace's security scope is held, so that a lint still reading the
    /// workspace keeps it open after the workspace changes or closes.
    private let securityScopes: HeldSecurityScopes
    /// The current workspace's security scope, if one is held open (so it can be
    /// released when the workspace changes or closes).
    private(set) var activeScope: HeldSecurityScopes.Hold?
    /// The clock that stamps `Workspace.lastOpened`.
    private let now: DateProvider

    // MARK: - Initialization

    /// Initialize the workspace manager with the specified user defaults and an
    /// optional security-scoped bookmark store (sandboxed target only).
    public init(
        userDefaults: UserDefaults = .standard,
        bookmarkStore: (any SecurityScopedBookmarkStoring)? = nil,
        securityScopes: HeldSecurityScopes = .shared,
        now: DateProvider = .system
    ) {
        self.userDefaults = userDefaults
        self.bookmarkStore = bookmarkStore
        self.securityScopes = securityScopes
        self.now = now
        loadRecentWorkspaces()
        loadDismissedCustomRuleNames()
    }

    // MARK: - Security-Scoped Access

    /// Regain (from a stored bookmark) or establish (for a freshly picked folder)
    /// sandbox access to the folder at `url`, and return its held scope. `nil` when no
    /// bookmark store is configured (non-sandboxed target).
    ///
    /// Leaves the current workspace's scope alone: the caller swaps the new scope in
    /// once the folder has validated, or releases it if it hasn't.
    ///
    /// The workspace's *identity* stays `url` (the caller keeps using it): a
    /// resolved bookmark may report a symlink-canonicalized path
    /// (`/var` → `/private/var`), but the security scope is granted to the folder
    /// itself, so reads via the original path succeed once the scope is held.
    private func beginAccess(to url: URL) -> HeldSecurityScopes.Hold? {
        guard let bookmarkStore else { return nil }
        if let resolved = bookmarkStore.resolveURL(forPath: url.path) {
            return holdScope(of: resolved)
        }
        // Freshly granted URL (e.g. from NSOpenPanel): hold the scope and persist
        // a bookmark, keyed by this path, so the folder can be reopened next launch.
        let scope = holdScope(of: url)
        bookmarkStore.saveBookmark(for: url)
        return scope
    }

    /// Start the security scope `scopedURL` carries and hold it until it's released.
    private func holdScope(of scopedURL: URL) -> HeldSecurityScopes.Hold {
        _ = scopedURL.startAccessingSecurityScopedResource()
        return securityScopes.hold { scopedURL.stopAccessingSecurityScopedResource() }
    }

    /// Release the currently held security scope, if any. It ends once no lint that
    /// started while it was open is still running.
    private func endAccess() {
        if let activeScope {
            securityScopes.release(activeScope)
        }
        activeScope = nil
    }

    // MARK: - Workspace Selection

    /// Open a workspace from a file URL. The open one stays if the user has unsaved changes there and, when
    /// asked, would rather keep it open.
    public func openWorkspace(at url: URL) throws {
        // Resolve sandbox access first (regain via bookmark for a recents reopen,
        // or persist one for a fresh pick), because validating reads the folder.
        // Identity stays `url`; the scope is held on the folder so reads via this
        // path succeed.
        let newScope = beginAccess(to: url)

        // The current workspace keeps its scope until the new folder has validated:
        // a folder that fails leaves `currentWorkspace` as it was, so its scope has to
        // stay too, or every later read of it fails in the sandbox.
        do {
            // Validate that the URL is a directory
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                throw WorkspaceError.notADirectory
            }

            // Validate that it's a valid Swift project workspace
            try validateSwiftWorkspace(at: url)
        } catch {
            if let newScope {
                securityScopes.release(newScope)
            }
            throw error
        }

        // Asked only now, so that a folder that can't be opened costs nobody their changes.
        if let currentWorkspace, currentWorkspace.path != url,
           !unsavedChanges.canLeave(currentWorkspace, for: .openingAnotherWorkspace) {
            if let newScope {
                securityScopes.release(newScope)
            }
            return
        }
        endAccess()
        activeScope = newScope

        // Both branches stamp `lastOpened`, because both of them are an open. Only the
        // already-in-recents branch used to, which left the value nil until the second open.
        let openedAt = now()

        // Check if workspace already exists in recent workspaces
        if let existingIndex = recentWorkspaces.firstIndex(where: { $0.path == url }) {
            // Move existing workspace to top
            let existing = recentWorkspaces.remove(at: existingIndex)
            var updated = existing
            updated.lastOpened = openedAt
            recentWorkspaces.insert(updated, at: 0)
            currentWorkspace = updated
            // Persist the reordered list so the "most recent" order survives relaunch;
            // the new-workspace branch persists via addToRecentWorkspaces below.
            saveRecentWorkspaces()
        } else {
            // A folder that was opened before keeps its id: its violations are stored under it
            var workspace = Workspace(path: url, id: savedWorkspaceID(for: url) ?? UUID())
            workspace.lastOpened = openedAt
            saveWorkspaceIDs([url.path: workspace.id])
            currentWorkspace = workspace
            addToRecentWorkspaces(workspace)
        }

        // Check if config file exists
        checkConfigFileExists()
        workspaceOpened()
    }

    /// Whether the app can quit: nothing is unsaved, or the user, when asked, has saved it or let it go.
    public func canQuit() -> Bool {
        guard let currentWorkspace else { return true }
        return unsavedChanges.canLeave(currentWorkspace, for: .quitting)
    }

    /// Close the current workspace
    public func closeWorkspace() {
        endAccess()
        currentWorkspace = nil
        configFileMissing = false
        configCustomRuleIds = []
    }
}
