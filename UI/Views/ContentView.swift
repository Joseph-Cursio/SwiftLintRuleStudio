//
//  ContentView.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import AppKit
import SwiftLintRuleStudioCore
import SwiftUI
import UniformTypeIdentifiers

/// The bar along the bottom: the open workspace, and how many rules are loaded.
///
/// Takes the three values it shows. `ContentView` holds ten pieces of state — the sidebar
/// selection, the search text, the column visibility, two error flags, the workspace picker — and
/// re-renders on every one of them; none of those changes anything here.
private struct ContentStatusBar: View {
    let workspacePath: String?
    let isLoadingRules: Bool
    let ruleCount: Int

    var body: some View {
        HStack(spacing: 12) {
            if let workspacePath {
                Label(workspacePath, systemImage: "folder")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if isLoadingRules {
                ProgressView()
                    .controlSize(.small)
                    .progressViewStyle(.circular)
            } else if ruleCount > 0 {
                Text("\(ruleCount) rules")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(.bar)
    }
}

struct ContentView: View {
    @Environment(\.ruleRegistry) var ruleRegistry: RuleRegistry
    @Environment(\.dependencies) var dependencies: DependencyContainer
    @Environment(\.appCapabilities) private var capabilities: Set<AppCapability>
    @State private var errorMessage: String?
    @State private var showError: Bool = false
    @State private var didApplyUITestOverrides = false

    @State private var selection: AppSection? = .rules
    // swiftlint:disable:next unused_declaration - read only through its $binding
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    // swiftlint:disable:next unused_declaration - read only through its $binding
    @State private var searchText: String = ""
    // swiftlint:disable:next unused_declaration - read only through its $binding
    @State private var selectedRuleId: String?
    @State private var ruleBrowserViewModel: RuleBrowserViewModel?
    @State private var showWorkspacePicker = false

    /// Designated initializer. The default `initialSelection: .rules`
    /// preserves the behaviour of `ContentView()` for production call
    /// sites while letting a caller open on another section.
    init(initialSelection: AppSection? = .rules) {
        self._selection = State(initialValue: initialSelection)
    }

    var body: some View {
        Group {
            if TagResolutionHarness.isEnabled {
                TagResolutionHarnessView()
            } else if !dependencies.onboardingManager.hasCompletedOnboarding {
                OnboardingView(
                    onboardingManager: dependencies.onboardingManager,
                    workspaceManager: dependencies.workspaceManager,
                    swiftLintCLI: dependencies.swiftLintCLI
                )
            } else if dependencies.workspaceManager.currentWorkspace == nil {
                WorkspaceSelectionView(workspaceManager: dependencies.workspaceManager)
            } else {
                mainNavigationView
            }
        }
        .task { await loadRulesOnLaunch() }
        .onChange(of: dependencies.workspaceManager.currentWorkspace?.id) {
            dependencies.workspaceManager.checkConfigFileExists()
            dependencies.workspaceManager.checkConfigRuleLists()
        }
        .onAppear(perform: handleOnAppear)
        // The banners, and the edits no pane shows, follow the file on every screen.
        .onConfigurationChange(perform: followConfigurationChange)
        .alert("Error Loading Rules", isPresented: TestGuard.alertBinding($showError)) {
            errorAlertActions
        } message: {
            Text(errorMessage ?? "Unknown error occurred while loading SwiftLint rules.")
        }
    }

    /// The status bar sits *below* the split view rather than in its bottom safe area. As a
    /// `safeAreaInset` it covered the bottom of every screen built on `HSplitView` — Violations,
    /// Version History, Config Map — because the AppKit-backed split view ignores SwiftUI's safe
    /// area, and Version History's Cancel and Save Changes buttons ended up under the bar.
    private var mainNavigationView: some View {
        VStack(spacing: 0) {
            splitView
            ContentStatusBar(
                workspacePath: dependencies.workspaceManager.currentWorkspace?.path.path(),
                isLoadingRules: ruleRegistry.isLoading,
                ruleCount: ruleRegistry.rules.count
            )
        }
        // On the whole window, status bar included, so a folder can be dropped anywhere.
        .fileImporter(
            isPresented: $showWorkspacePicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false,
            onCompletion: handleFileImport
        )
        .onReceive(NotificationCenter.default.publisher(for: .openWorkspaceRequested)) { _ in
            showWorkspacePicker = true
        }
        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleDrop)
    }

    private var splitView: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(selection: $selection)
                .navigationTitle(Bundle.main.appDisplayName)
                .listStyle(.sidebar)
        } detail: {
            detailContent
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 260, max: 340)
        .toolbar { toolbarContent }
        .navigationSubtitle(dependencies.workspaceManager.currentWorkspace?.name ?? "")
        .toolbarTitleMenu { titleMenuContent }
    }

    private var detailContent: some View {
        VStack(spacing: 0) {
            if dependencies.workspaceManager.configFileMissing {
                ConfigRecommendationView(workspaceManager: dependencies.workspaceManager)
                    .padding()
            }
            if let problem = dependencies.workspaceManager.configRuleListsProblem,
               let configPath = dependencies.workspaceManager.currentWorkspace?.configPath {
                RuleListsProblemBanner(problem: problem, configPath: configPath)
                    .padding()
                    .id(configPath)
            }
            // The Config Map says so itself, beside the files.
            if selection != .configMap, let problem = dependencies.workspaceManager.ignoredConfigProblem {
                IgnoredConfigurationBanner(problem: problem)
                    .padding()
            }
            // The Config Map has its own warning, beside the file that defines the rule.
            if selection != .configMap, !customRuleConflicts.isEmpty {
                CustomRuleNameBanner(conflicts: customRuleConflicts) {
                    dependencies.workspaceManager.dismiss(customRuleConflicts)
                }
                .padding()
            }
            SectionDetailView(
                selection: $selection,
                searchText: $searchText,
                selectedRuleId: $selectedRuleId,
                ruleBrowserViewModel: ruleBrowserViewModel
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var customRuleConflicts: [CustomRuleConflict] {
        dependencies.workspaceManager.customRuleConflicts(with: ruleRegistry.rules)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if selection == .rules {
                Button {
                    Task { _ = try? await ruleRegistry.loadRules() }
                } label: {
                    Label("Reload Rules", systemImage: "arrow.clockwise")
                }
                .help("Reload SwiftLint rules")
                .accessibilityIdentifier("ContentViewReloadRulesButton")
            }
            // No violations refresh here: ViolationInspectorView puts its own in the toolbar.
        }
    }

    /// Derived from `AppSection.allCases` rather than transcribed.
    ///
    /// It used to be eleven hand-written buttons, and it listed eleven of the twelve sections —
    /// Config Map was missing, reachable only from the sidebar. Deriving the menu is what stops
    /// that happening again: adding a case to the enum now adds the destination here. Sections
    /// this edition doesn't offer are left out, as they are in the sidebar.
    @ViewBuilder
    private var titleMenuContent: some View {
        ForEach(AppSection.allCases.filter { $0.isAvailable(with: capabilities) }, id: \.self) { section in
            Button(section.title) { selection = section }
        }
    }

    @ViewBuilder
    private var errorAlertActions: some View {
        Button("OK") {
            errorMessage = nil
            showError = false
        }
        Button("Retry") {
            Task {
                do {
                    _ = try await ruleRegistry.loadRules()
                } catch {
                    errorMessage = error.localizedDescription
                    showError = true
                }
            }
        }
    }

    private func loadRulesOnLaunch() async {
        do {
            _ = try await ruleRegistry.loadRules()
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    private func handleOnAppear() {
        UnsavedChangesAlert.use(for: dependencies.workspaceManager.unsavedChanges)
        dependencies.workspaceManager.checkConfigFileExists()
        dependencies.workspaceManager.checkConfigRuleLists()
        if ruleBrowserViewModel == nil {
            ruleBrowserViewModel = RuleBrowserViewModel(ruleRegistry: ruleRegistry)
        }
        if !didApplyUITestOverrides {
            didApplyUITestOverrides = true
            applyUITestOverrides()
        }
    }

    private func followConfigurationChange() {
        dependencies.workspaceManager.checkConfigFileExists()
        dependencies.workspaceManager.checkConfigRuleLists()
        dependencies.workspaceManager.unsavedChanges.reloadKeptRules()
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        if case .success(let urls) = result, let url = urls.first {
            do {
                try dependencies.workspaceManager.openWorkspace(at: url)
            } catch {
                errorMessage = error.localizedDescription
                showError = true
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        Task {
            guard let item = try? await provider.loadItem(
                forTypeIdentifier: UTType.fileURL.identifier
            ),
                  let data = item as? Data,
                  let dropURL = URL(dataRepresentation: data, relativeTo: nil)
            else { return }
            do {
                try dependencies.workspaceManager.openWorkspace(at: dropURL)
            } catch {
                errorMessage = error.localizedDescription
                showError = true
            }
        }
        return true
    }
}

#Preview {
    let cacheManager = CacheManager()
    let swiftLintCLI = UnconfiguredSwiftLintBackend()
    let ruleRegistry = RuleRegistry(swiftLintCLI: swiftLintCLI, cacheManager: cacheManager)
    let container = DependencyContainer(
        swiftLintCLI: swiftLintCLI,
        ruleRegistry: ruleRegistry,
        cacheManager: cacheManager
    )

    return ContentView()
        .environment(\.ruleRegistry, ruleRegistry)
        .environment(\.dependencies, container)
}
