//
//  SwiftLintRuleExplorerApp.swift
//  SwiftLintRuleExplorer
//
//  Entry point for the sandboxed (Mac App Store) edition. Identical shared UI
//  to Studio, but its composition root injects the in-process SwiftLint backend
//  instead of the subprocess one — no external `swiftlint` binary, so it runs
//  under the App Sandbox.
//

import AppKit
import SwiftLintInProcessBackend
import SwiftLintRuleStudioCore
import SwiftUI

private final class ExplorerAppDelegate: NSObject, NSApplicationDelegate {
    static var workspaceManager: WorkspaceManager?

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        UnsavedChangesAlert.replyToQuitting(Self.workspaceManager)
    }
}

@main
struct SwiftLintRuleExplorerApp: App {
    @State private var ruleRegistry: RuleRegistry
    @State private var dependencyContainer: DependencyContainer

    @NSApplicationDelegateAdaptor(ExplorerAppDelegate.self)
    // swiftlint:disable:next unused_declaration - the property wrapper installs the app delegate; nothing reads it
    private var appDelegate

    init() {
        // Set the sandbox-safety env vars (SWIFTLINT_DISABLE_SOURCEKIT +
        // SWIFTLINT_SWIFT_VERSION) BEFORE any SwiftLintFramework symbol is touched.
        // A GUI .app doesn't inherit shell env, so this must happen in code, first.
        SwiftLintInProcessActor.prepare()

        let cacheManager = CacheManager()
        let backend = SwiftLintInProcessActor()
        let registry = RuleRegistry(swiftLintCLI: backend, cacheManager: cacheManager)
        // Sandboxed: persist security-scoped bookmarks so recent workspaces can be
        // reopened across launches.
        let workspaceManager = WorkspaceManager(
            userDefaults: .standard, bookmarkStore: UserDefaultsBookmarkStore()
        )
        let container = DependencyContainer(
            swiftLintCLI: backend, ruleRegistry: registry, cacheManager: cacheManager,
            workspaceManager: workspaceManager
        )
        container.automaticAnalysis.start()

        _ruleRegistry = State(initialValue: registry)
        _dependencyContainer = State(initialValue: container)
        ExplorerAppDelegate.workspaceManager = workspaceManager
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.ruleRegistry, ruleRegistry)
                .environment(\.dependencies, dependencyContainer)
                // Sandboxed edition: no external-tool capabilities (no swiftlint
                // binary to detect, no `xed` to launch under the sandbox).
                .environment(\.appCapabilities, [])
        }
        .defaultSize(width: 1_100, height: 700)
        .windowResizability(.contentMinSize)
        .commands { ExplorerHelpCommands() }

        Window("\(Bundle.main.appDisplayName) Help", id: ExplorerHelpCommands.windowID) {
            ExplorerHelpView()
                .environment(\.dependencies, dependencyContainer)
        }
        .defaultSize(width: 620, height: 640)
        .windowResizability(.contentMinSize)
    }
}
