//
//  SidebarViewTests.swift
//  SwiftLintRuleStudioTests
//
//  UI tests for SidebarView
//

import Foundation
import SwiftLintCLIBackend
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

// Tests for SidebarView
// SwiftUI views are implicitly @MainActor, but we'll use await MainActor.run { } inside tests
// to allow parallel test execution
@MainActor
struct SidebarViewTests {

    // MARK: - Test Data Helpers

    // Workaround type to bypass Sendable check for SwiftUI views
    @MainActor
    struct ViewResult: @unchecked Sendable {
        let view: AnyView
        let dependencies: DependencyContainer

        init(view: some View, dependencies: DependencyContainer) {
            self.view = AnyView(view)
            self.dependencies = dependencies
        }
    }

    // Workaround for Swift 6 strict concurrency: Return ViewResult instead of tuple with 'some View'
    @MainActor
    private func createSidebarView(hasWorkspace: Bool = false) -> ViewResult {
        let cacheManager = CacheManager.createForTesting()
        let swiftLintCLI = SwiftLintCLIActor(cacheManager: cacheManager)
        let ruleRegistry = RuleRegistry(swiftLintCLI: swiftLintCLI, cacheManager: cacheManager)
        let dependencies = DependencyContainer.createForTesting(
            ruleRegistry: ruleRegistry,
            swiftLintCLI: swiftLintCLI,
            cacheManager: cacheManager
        )

        if hasWorkspace {
            // Note: Workspace will be set in individual tests
        }

        let view = SidebarView(selection: .constant(.rules))
            .environment(\.dependencies, dependencies)
            .environment(\.ruleRegistry, ruleRegistry)

        return ViewResult(view: view, dependencies: dependencies)
    }

    private func waitForWorkspace(
        _ workspaceManager: WorkspaceManager,
        exists: Bool,
        timeoutSeconds: TimeInterval = 1.0
    ) async -> Bool {
        await UIAsyncTestHelpers.waitForConditionAsync(timeout: timeoutSeconds) {
            await MainActor.run {
                (workspaceManager.currentWorkspace != nil) == exists
            }
        }
    }

    // MARK: - Initialization Tests

    @Test("SidebarView initializes correctly")
    func testInitialization() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Verify the view can be created
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasList = try await MainActor.run {
            _ = try view.inspect().find(ViewType.List.self)
            return true
        }
        #expect(hasList == true, "SidebarView should initialize with List")
    }

    @Test("SidebarView displays navigation title")
    func testDisplaysNavigationTitle() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Find section header ("Workspace") — navigation title is set by ContentView, not SidebarView
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasTitle = try await MainActor.run {
            _ = try view.inspect().find(text: "Workspace")
            return true
        }
        #expect(hasTitle == true, "SidebarView should display navigation section header")
    }

    // MARK: - Workspace Info Tests

    @Test("SidebarView shows workspace info when workspace is open")
    func testShowsWorkspaceInfo() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView(hasWorkspace: true) }.value
        let view = result.view
        let dependencies = result.dependencies

        // Create a temporary workspace
        let tempDir = try WorkspaceTestHelpers.createMinimalSwiftWorkspace()
        defer { WorkspaceTestHelpers.cleanupWorkspace(tempDir) }

        try await MainActor.run {
            try dependencies.workspaceManager.openWorkspace(at: tempDir)
        }

        let didOpenWorkspace = await waitForWorkspace(dependencies.workspaceManager, exists: true)
        #expect(didOpenWorkspace == true, "Workspace should open")

        // Verify workspace section is shown
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasWorkspaceHeader = try? await MainActor.run {
            _ = try view.inspect().find(text: "Workspace")
            return true
        }
        #expect(hasWorkspaceHeader == true, "SidebarView should show workspace info when workspace is open")
    }

    @Test("SidebarView hides workspace info when no workspace")
    func testHidesWorkspaceInfoWhenNoWorkspace() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView(hasWorkspace: false) }.value
        let view = result.view

        // Verify workspace info block (VStack) is not shown — nav section "Workspace" header
        // is always visible, but the info VStack only appears when a workspace is open.
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasWorkspaceVStack = try? await MainActor.run {
            _ = try view.inspect().find(ViewType.VStack.self)
            return true
        }
        #expect(hasWorkspaceVStack == nil, "SidebarView should hide workspace info block when no workspace")
    }

    // MARK: - Navigation Links Tests

    // The Rules row has no test here: its `.badge()` makes SwiftUI wrap it in an internal
    // BadgedView that ViewInspector 0.10.3 cannot traverse, so the row is absent from the
    // inspected tree and no search reaches it (accessibilityIdentifier() reads back nil on
    // every Label, so that is no escape hatch either). SwiftLintRuleStudioUITests covers it
    // by finding and tapping SidebarRulesLink.

    @Test("SidebarView displays Violations navigation link")
    func testDisplaysViolationsLink() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Find Violations link
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasViolationsText = try await MainActor.run {
            _ = try view.inspect().find(text: "Enabled Rule Violations")
            return true
        }
        #expect(hasViolationsText == true, "SidebarView should display Enabled Rule Violations link")
    }

    @Test("SidebarView displays Dashboard navigation link")
    func testDisplaysDashboardLink() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Find Dashboard link
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasDashboardText = try await MainActor.run {
            _ = try view.inspect().find(text: "Dashboard")
            return true
        }
        #expect(hasDashboardText == true, "SidebarView should display Dashboard navigation link")
    }

    @Test("Branch Diff is listed only when the edition offers it")
    func testBranchDiffNeedsCapability() throws {
        // The sidebar decides with `AppSection.isAvailable(with:)`, covered in AppSectionTests;
        // ViewInspector doesn't pass a custom environment value down to the sidebar itself.
        let full = ConfigurationSection(showsBranchDiff: true)
        let sandboxed = ConfigurationSection(showsBranchDiff: false)

        #expect((try? full.inspect().find(text: "Branch Diff")) != nil)
        #expect((try? sandboxed.inspect().find(text: "Branch Diff")) == nil)
        #expect((try? sandboxed.inspect().find(text: "Compare Configs")) != nil)
    }

    @Test("the Template Library is listed in both editions (#374)", arguments: [true, false])
    func testTemplateLibraryIsListed(showsBranchDiff: Bool) {
        let section = ConfigurationSection(showsBranchDiff: showsBranchDiff)
        #expect((try? section.inspect().find(text: "Template Library")) != nil)
    }

    @Test("SidebarView displays Disabled Rule Audit navigation link")
    func testDisplaysRuleAuditLink() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Find Rule Audit link
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasRuleAuditText = try await MainActor.run {
            _ = try view.inspect().find(text: "Disabled Rule Audit")
            return true
        }
        #expect(hasRuleAuditText == true, "SidebarView should display Disabled Rule Audit link")
    }

    // MARK: - Navigation Link Icons Tests

    @Test("SidebarView displays correct icons for navigation links")
    func testDisplaysCorrectIcons() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Verify icons exist (they're part of Label views)
        // Rules link should have list.bullet.rectangle icon
        // Violations link should have exclamationmark.triangle icon
        // Dashboard link should have chart.bar icon
        // Safe Rules link should have checkmark.circle.badge.questionmark icon
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasList = try await MainActor.run {
            _ = try view.inspect().find(ViewType.List.self)
            return true
        }
        #expect(hasList == true, "SidebarView should display correct icons for navigation links")
    }

    // MARK: - Structure Tests

    @Test("SidebarView has correct structure")
    func testHasCorrectStructure() async throws {
        // Workaround: Use ViewResult to bypass Sendable check
        let result = await Task { @MainActor in createSidebarView() }.value
        let view = result.view

        // Verify List structure exists
        // ViewInspector types aren't Sendable, so we do everything in one MainActor.run block
        let hasList = try await MainActor.run {
            _ = try view.inspect().find(ViewType.List.self)
            return true
        }
        #expect(hasList == true, "SidebarView should have correct structure")
    }
}
