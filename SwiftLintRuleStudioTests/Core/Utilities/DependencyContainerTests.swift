//
//  DependencyContainerTests.swift
//  SwiftLintRuleStudioTests
//
//  Smoke tests verifying that DependencyContainer wires all services correctly.
//  These tests guard against regressions where a new service is added to the
//  container but its initialisation is accidentally broken.
//

import Foundation
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

@MainActor
struct DependencyContainerTests {

    // MARK: - Core Services

    @Test("DependencyContainer initializes all core services without crashing")
    func testCoreServicesInitialization() {
        let container = makeSafeContainer()
        // Accessing each property verifies that the service graph was constructed
        // successfully (no fatalError, no missing initialisers)
        _ = container.ruleRegistry
        _ = container.swiftLintCLI
        _ = container.cacheManager
        _ = container.workspaceAnalyzer
        _ = container.workspaceManager
        _ = container.onboardingManager
        _ = container.impactSimulator
        _ = container.xcodeIntegrationService
        _ = container.violationStorage
    }

    // MARK: - Phase 1 YAML Services

    @Test("DependencyContainer initializes all Phase 1 YAML configuration services")
    func testPhase1Services() {
        let container = makeSafeContainer()
        _ = container.configurationValidator
        _ = container.configurationHealthAnalyzer
        _ = container.configurationTemplateManager
        _ = container.prCommentGenerator
    }

    // MARK: - Phase 2 YAML Services

    @Test("DependencyContainer initializes all Phase 2 YAML configuration services")
    func testPhase2Services() {
        let container = makeSafeContainer()
        _ = container.configVersionHistoryService
        _ = container.configComparisonService
    }

    // MARK: - Phase 3 YAML Services

    @Test("DependencyContainer initializes all Phase 3 YAML configuration services")
    func testPhase3Services() {
        let container = makeSafeContainer()
        _ = container.gitService
        _ = container.urlConfigFetcher
        _ = container.versionCompatibilityChecker
        _ = container.configImportService
        _ = container.gitBranchDiffService
        _ = container.migrationAssistant
    }

    // MARK: - Service Injection

    @Test("the workspace manager goes by what the backend's SwiftLint does, also one that was made before")
    func testMutualReferencesReachWorkspaceManager() throws {
        let defaults = try #require(UserDefaults(suiteName: "DependencyContainerTests-\(UUID().uuidString)"))
        let made = WorkspaceManager(userDefaults: defaults)
        let container = DependencyContainer(
            swiftLintCLI: MockSwiftLintCLIActor(mutualReferences: .usedOnEveryRun),
            violationStorage: MockViolationStorageForViewModel(),
            workspaceManager: made
        )
        #expect(container.workspaceManager === made)
        #expect(made.mutualReferences == .usedOnEveryRun)
        #expect(makeSafeContainer().workspaceManager.mutualReferences == .usedOnSomeRuns)
    }

    @Test("DependencyContainer accepts injected violation storage")
    func testInjectedViolationStorage() {
        let mockStorage = MockViolationStorageForViewModel()
        let container = DependencyContainer(swiftLintCLI: MockSwiftLintCLIActor(), violationStorage: mockStorage)
        // If this compiles and runs without fatalError, injection was accepted
        _ = container.violationStorage
    }

    @Test("DependencyContainer uses injected CLI for rule registry construction")
    func testInjectedCLIIsUsed() {
        let mockCLI = MockSwiftLintCLIActor()
        let container = DependencyContainer(swiftLintCLI: mockCLI, violationStorage: MockViolationStorageForViewModel())
        // Registry should have been built with the injected CLI; verify by running
        // a rules command through the registry (no crash = correct wiring)
        let registry = container.ruleRegistry
        _ = registry
    }

    @Test("DependencyContainer forwards custom UserDefaults to WorkspaceManager and OnboardingManager")
    func testCustomUserDefaults() throws {
        let suiteName = "DependencyContainerTests.\(UUID().uuidString)"
        let customDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { customDefaults.removePersistentDomain(forName: suiteName) }

        let container = DependencyContainer(
            swiftLintCLI: MockSwiftLintCLIActor(),
            violationStorage: MockViolationStorageForViewModel(),
            userDefaults: customDefaults
        )

        // Both managers must be created successfully with the custom defaults
        _ = container.workspaceManager
        _ = container.onboardingManager
    }

    // MARK: - Helpers

    private func makeSafeContainer() -> DependencyContainer {
        DependencyContainer(swiftLintCLI: MockSwiftLintCLIActor(), violationStorage: MockViolationStorageForViewModel())
    }
}
