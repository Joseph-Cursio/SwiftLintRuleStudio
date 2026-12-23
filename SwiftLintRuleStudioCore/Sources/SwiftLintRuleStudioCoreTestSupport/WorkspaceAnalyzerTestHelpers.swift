//
//  WorkspaceAnalyzerTestHelpers.swift
//  SwiftLintRuleStudioTests
//
//  Helper utilities for WorkspaceAnalyzer tests
//

import Foundation
import LintStudioCore
import SwiftLintCLISeam
@testable import SwiftLintRuleStudioCore

// @unchecked Sendable: Test mock with controlled single-threaded access in tests
public final class MockViolationStorage: ViolationStorageProtocol, @unchecked Sendable {
    public var storedViolations: [Violation] = []
    /// When each workspace's last recorded analysis ran.
    public var analysisDates: [UUID: Date] = [:]

    public func storeViolations(_ violations: [Violation], for _: UUID) async throws {
        await Task.yield()
        storedViolations = violations
    }

    public func fetchViolations(filter _: ViolationFilter, workspaceId _: UUID?) async throws -> [Violation] {
        await Task.yield()
        return storedViolations
    }

    public func getViolationCount(filter _: ViolationFilter, workspaceId _: UUID?) async throws -> Int {
        await Task.yield()
        return storedViolations.count
    }

    public func suppressViolations(_: [UUID], reason _: String) async throws {
        await Task.yield()
    }

    public func resolveViolations(_: [UUID]) async throws {
        await Task.yield()
    }

    public func unsuppressViolations(_: [UUID]) async throws {
        await Task.yield()
    }

    public func reopenViolations(_: [UUID]) async throws {
        await Task.yield()
    }

    public func deleteViolations(for _: UUID) async throws {
        await Task.yield()
    }

    public func recordAnalysis(of workspaceId: UUID, at date: Date) async throws {
        await Task.yield()
        analysisDates[workspaceId] = date
    }

    public func hasAnalysis(of workspaceId: UUID) async throws -> Bool {
        await Task.yield()
        return analysisDates[workspaceId] != nil
    }
}

/// Test helpers for workspace analyzer tests
public enum WorkspaceAnalyzerTestHelpers {
    /// Create a temporary workspace analyzer and run an operation against it
    public static func withWorkspaceAnalyzer<T: Sendable>(
        swiftLintCLI: SwiftLintCLIProtocol,
        violationStorage: ViolationStorageProtocol,
        operation: @MainActor @escaping (WorkspaceAnalyzer) async throws -> T
    ) async throws -> T {
        try await Task { @MainActor in
            let isolatedTracker = FileTracker.createForTesting()
            let analyzer = WorkspaceAnalyzer(
                swiftLintCLI: swiftLintCLI,
                violationStorage: violationStorage,
                fileTracker: isolatedTracker
            )
            return try await operation(analyzer)
        }.value
    }

    /// Create a mock SwiftLint CLI actor with default configuration
    public static func createMockSwiftLintCLIActor() -> MockSwiftLintCLIActor {
        MockSwiftLintCLIActor()
    }

    /// Configure a mock CLI actor with output and behavior options
    public static func setupMockCLI(
        _ mockCLI: MockSwiftLintCLIActor,
        output: Data,
        shouldFail _: Bool = false,
        shouldHang: Bool = false
    ) async {
        await mockCLI.setMockLintOutput(output)
        await mockCLI.setShouldHang(shouldHang)
    }

    /// Create a mock violation storage for testing
    public static func createMockViolationStorage() -> MockViolationStorage {
        MockViolationStorage()
    }

    /// Create a temporary workspace directory for testing
    public static func createTempWorkspace() async throws -> Workspace {
        let tempDir = TestTempDirectory.make("analyzer")

        return await MainActor.run {
            Workspace(path: tempDir)
        }
    }

    /// Poll until the analyzer reaches the expected analyzing state or timeout
    public static func waitForAnalyzingState(
        _ analyzer: WorkspaceAnalyzer,
        expected: Bool,
        timeoutSeconds: TimeInterval = 0.2
    ) async -> Bool {
        let startTime = Date.now
        while Date.now.timeIntervalSince(startTime) < timeoutSeconds {
            let current = await MainActor.run { analyzer.isAnalyzing }
            if current == expected { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        // On a busy machine the sleep can outlast the timeout, so look once more before giving up.
        return await MainActor.run { analyzer.isAnalyzing } == expected
    }

    /// Remove a temporary workspace directory
    public static func cleanupTempWorkspace(_ workspace: Workspace) {
        try? FileManager.default.removeItem(at: workspace.path)
    }
}
