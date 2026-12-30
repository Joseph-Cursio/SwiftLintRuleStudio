//
//  SwiftLintRuleStudioApp.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import SwiftUI
#if os(macOS)
import AppKit
import SwiftLintCLIBackend
import SwiftLintRuleStudioCore
import UserNotifications
#endif

private struct AppSettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            LintSettingsView()
                .tabItem { Label("Linting", systemImage: "chevron.left.forwardslash.chevron.right") }
        }
        .padding()
        .frame(width: 520, height: 380)
    }
}

private struct GeneralSettingsView: View {
    @AppStorage("autoUpdate") private var autoUpdate = true
    @AppStorage("sendUsageData") private var sendUsageData = false

    var body: some View {
        Form {
            Toggle("Check for updates automatically", isOn: $autoUpdate)
            Toggle("Send anonymous usage data", isOn: $sendUsageData)
        }
        .padding()
    }
}

private struct LintSettingsView: View {
    @AppStorage("experimentalRules") private var experimentalRules = false
    @AppStorage("inlineHints") private var inlineHints = true

    var body: some View {
        Form {
            Toggle("Enable experimental rules", isOn: $experimentalRules)
            Toggle("Show inline hints", isOn: $inlineHints)
        }
        .padding()
    }
}

#if os(macOS)
@MainActor
final class UITestWindowBootstrapper: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    static var dependencies: (RuleRegistry, DependencyContainer)?
    /// Retained to prevent ARC from deallocating the window after creation.
    /// Never read directly — ownership is the sole purpose of this property.
    private var window: NSWindow?

    func applicationDidFinishLaunching(_: Notification) {
        UNUserNotificationCenter.current().delegate = self

        guard ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        guard NSApp.windows.isEmpty else { return }
        guard let dependencies = Self.dependencies else { return }

        let rootView = ContentView()
            .environment(\.ruleRegistry, dependencies.0)
            .environment(\.dependencies, dependencies.1)
        let hostingView = NSHostingView(rootView: rootView)
        let testWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 700),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        testWindow.title = "SwiftLintRuleStudio"
        testWindow.contentView = hostingView
        testWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = testWindow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        UnsavedChangesAlert.replyToQuitting(Self.dependencies?.1.workspaceManager)
    }

    func applicationDockMenu(_: NSApplication) -> NSMenu? {
        guard let workspaceManager = Self.dependencies?.1.workspaceManager else { return nil }
        let recentWorkspaces = workspaceManager.recentWorkspaces.prefix(5)
        guard !recentWorkspaces.isEmpty else { return nil }

        let menu = NSMenu()
        for workspace in recentWorkspaces {
            let item = NSMenuItem(
                title: workspace.name,
                action: #selector(openRecentWorkspaceFromDock(_:)),
                keyEquivalent: ""
            )
            item.representedObject = workspace.path
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    @objc private func openRecentWorkspaceFromDock(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        try? Self.dependencies?.1.workspaceManager.openWorkspace(at: url)
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification,
        // swiftlint:disable:next unneeded_escaping - must match the UNUserNotificationCenterDelegate requirement
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive _: UNNotificationResponse,
        // swiftlint:disable:next unneeded_escaping - must match the UNUserNotificationCenterDelegate requirement
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            NSApp.activate(ignoringOtherApps: true)
        }
        completionHandler()
    }
}
#endif

@main
struct SwiftLintRuleStudioApp: App {
    @State private var ruleRegistry: RuleRegistry
    @State private var dependencyContainer: DependencyContainer

#if os(macOS)
    @NSApplicationDelegateAdaptor(UITestWindowBootstrapper.self)
    // swiftlint:disable:next unused_declaration - the property wrapper installs the app delegate; nothing reads it
    private var uiTestWindowBootstrapper
#endif

    init() {
        let cacheManager = CacheManager()
        let swiftLintCLI = SwiftLintCLIActor(cacheManager: cacheManager)
        let registry = RuleRegistry(swiftLintCLI: swiftLintCLI, cacheManager: cacheManager)
        let container = DependencyContainer(
            swiftLintCLI: swiftLintCLI, ruleRegistry: registry, cacheManager: cacheManager,
            urlConfigFetcher: UITestConfigFetcher.requested
        )
        container.automaticAnalysis.start()

        _ruleRegistry = State(initialValue: registry)
        _dependencyContainer = State(initialValue: container)
#if os(macOS)
        UITestWindowBootstrapper.dependencies = (registry, container)
#endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.ruleRegistry, ruleRegistry)
                .environment(\.dependencies, dependencyContainer)
                .task { await requestNotificationPermission() }
        }
        .defaultSize(width: 1_100, height: 700)
        .windowResizability(.contentMinSize)
        .commands { appCommands }

        Settings {
            AppSettingsView()
                .environment(\.dependencies, dependencyContainer)
        }
    }

    @CommandsBuilder
    private var appCommands: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open Workspace…") {
                NotificationCenter.default.post(name: .openWorkspaceRequested, object: nil)
            }
            .keyboardShortcut("o", modifiers: .command)
        }

        CommandGroup(replacing: .saveItem) {
            Button("Save Configuration") {
                NotificationCenter.default.post(name: .saveConfigurationRequested, object: nil)
            }
            .keyboardShortcut("s", modifiers: .command)
        }

        CommandMenu("View") {
            Button("Toggle Detail Panel") {
                NotificationCenter.default.post(name: .toggleDetailPanelRequested, object: nil)
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
        }

        CommandMenu("Lint") {
            Button("Reload Rules") {
                Task { _ = try? await ruleRegistry.loadRules() }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Button("Run Lint") {
                NotificationCenter.default.post(name: .violationInspectorRefreshRequested, object: nil)
            }
            .keyboardShortcut(.return, modifiers: .command)
        }

        CommandGroup(replacing: .help) {
            Button("SwiftLint Rule Studio Help") {
                if let url = URL(string: "https://github.com/realm/SwiftLint") {
                    NSWorkspace.shared.open(url)
                }
            }
            Button("SwiftLint Rule Reference") {
                if let url = URL(string: "https://realm.github.io/SwiftLint/rule-directory.html") {
                    NSWorkspace.shared.open(url)
                }
            }
            Divider()
            Button("Report an Issue…") {
                if let url = URL(string: "https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues") {
                    NSWorkspace.shared.open(url)
                }
            }
        }

        SidebarCommands()
    }

#if os(macOS)
    private func requestNotificationPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound]
        )
    }
#endif
}
