//
//  FindingSwiftLintTests.swift
//  SwiftLintRuleStudioTests
//
//  The wizard's check for SwiftLint, and what follows from installing it while the wizard is open.
//

import Foundation
import SwiftLintCLIBackend
import SwiftLintCLISeam
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import SwiftUI
import Testing
import ViewInspector

/// A Mac on which SwiftLint can be installed while the app is open.
private actor StandInMac {
    private var path: String?
    private var isInShellPath = false
    private var isBroken = false
    private(set) var searches = 0

    func install(at path: String?, inShellPath: Bool = false) {
        self.path = path
        isInShellPath = inShellPath
    }

    func breakSwiftLint() {
        isBroken = true
    }

    private func exists(_ candidate: String) -> Bool {
        searches += 1
        return candidate == path
    }

    private func run(_ arguments: [String]) -> SwiftLintCommandOutput {
        guard path != nil || isInShellPath else {
            return SwiftLintCommandOutput(stdout: Data(), stderr: Data(), exitCode: 127)
        }
        guard !isBroken else {
            return SwiftLintCommandOutput(stdout: Data(), stderr: Data("bad CPU type".utf8), exitCode: 126)
        }
        let rules = makeRulesTableData(rows: [
            "| force_cast | no | no | yes | idiomatic | no | no | severity: error |",
        ])
        let output = arguments == ["version"] ? Data("0.65.1\n".utf8) : rules
        return SwiftLintCommandOutput(stdout: output, stderr: Data(), exitCode: 0)
    }

    @MainActor
    func makeCLI() -> SwiftLintCLIActor {
        SwiftLintCLIActor(
            cacheManager: CacheManager.createForTesting(),
            commandRunner: { _, arguments in await self.run(arguments) },
            fileExists: { path in await self.exists(path) },
            homeDirectory: URL(fileURLWithPath: "/Users/someone")
        )
    }
}

@Suite(.timeLimit(.minutes(1)))
@MainActor
struct FindingSwiftLintTests {
    private let mac = StandInMac()

    private func wizard(_ status: OnboardingView.SwiftLintStatus = .checking) -> OnboardingView {
        let onboarding = OnboardingManager(userDefaults: IsolatedUserDefaults.create(for: UUID().uuidString))
        onboarding.currentStep = .swiftLintCheck
        return OnboardingView(
            onboardingManager: onboarding,
            workspaceManager: WorkspaceManager.createForTesting(testName: UUID().uuidString),
            swiftLintCLI: mac.makeCLI(),
            swiftLintStatus: status
        )
    }

    private func wait(until condition: () async -> Bool) async {
        while await !condition(), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(await condition())
    }

    @Test("the wizard finds the SwiftLint that the app runs, also from Mint, and says which version it is", arguments: [
        "/opt/homebrew/bin/swiftlint", "/usr/local/bin/swiftlint", "/Users/someone/.mint/bin/swiftlint",
    ])
    func findsWhatTheAppRuns(path: String) async throws {
        await mac.install(at: path)
        let status = await wizard().detectSwiftLint()
        #expect(status == .installed(URL(fileURLWithPath: path), "0.65.1"))
        let step = try wizard(status).inspect()
        #expect(throws: Never.self) { try step.find(text: "0.65.1") }
        #expect(throws: Never.self) { try step.find(text: path) }
    }

    @Test("a SwiftLint that only the shell finds counts, and none at all doesn't")
    func goesByTheShell() async throws {
        #expect(await wizard().detectSwiftLint() == .notInstalled)
        await mac.install(at: nil, inShellPath: true)
        let status = await wizard().detectSwiftLint()
        #expect(status == .installed(nil, "0.65.1"))
        #expect(throws: Never.self) { try wizard(status).inspect().find(text: "SwiftLint is installed") }
    }

    @Test("a SwiftLint that is there but doesn't run isn't called installed, and the wizard says why")
    func foundButBroken() async throws {
        let path = "/usr/local/bin/swiftlint"
        await mac.install(at: path)
        await mac.breakSwiftLint()
        let status = await wizard().detectSwiftLint()
        guard case let .unusable(url, reason) = status else {
            Issue.record("\(status)")
            return
        }
        #expect(url.path == path)
        #expect(reason.contains("bad CPU type"))
        #expect(!status.isReady)
        let step = try wizard(status).inspect()
        #expect(throws: Never.self) { try step.find(text: reason) }
        #expect(throws: Never.self) { try step.find(button: "Check Again") }
    }

    @Test("Check Again looks again")
    func checkAgain() async throws {
        let before = await mac.searches
        try wizard(.notInstalled).inspect().find(button: "Check Again").tap()
        await wait { await mac.searches > before }
    }

    @Test("the rules load once the wizard is done when SwiftLint was installed during it")
    func rulesLoadAfterTheWizard() async throws {
        let container = DependencyContainer.createForTesting(
            swiftLintCLI: mac.makeCLI(), cacheManager: CacheManager.createForTesting()
        )
        let registry = container.ruleRegistry
        ViewHosting.host(
            view: ContentView().environment(\.ruleRegistry, registry).environment(\.dependencies, container)
        )
        defer { ViewHosting.expel() }
        await wait { registry.error != nil && !registry.isLoading }
        #expect(registry.rules.isEmpty)

        await mac.install(at: "/Users/someone/.mint/bin/swiftlint")
        container.onboardingManager.completeOnboarding()
        await wait { registry.rules.map(\.id) == ["force_cast"] }
    }
}
