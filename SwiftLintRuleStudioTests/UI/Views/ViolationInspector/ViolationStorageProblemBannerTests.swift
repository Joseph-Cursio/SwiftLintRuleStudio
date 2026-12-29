//
//  ViolationStorageProblemBannerTests.swift
//  SwiftLintRuleStudioTests
//

import Foundation
@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing
import ViewInspector

@MainActor
struct ViolationStorageProblemBannerTests {
    private let problem = ViolationStorageProblem(
        databasePath: URL(fileURLWithPath: "/tmp/violations.db"),
        reason: "file is not a database"
    )

    @Test("the banner gives the reason, and says that marks aren't kept and the file is unchanged")
    func message() throws {
        let banner = ViolationStorageProblemBanner(problem: problem) { _ in }
        let texts = try banner.inspect().findAll(ViewType.Text.self).map { try $0.string() }

        #expect(texts.first == "The app can't use its violations database")
        let message = try #require(texts.dropFirst().first)
        #expect(message.hasPrefix("The reason given is: file is not a database. "))
        #expect(message.contains("marks you add now are lost when you quit"))
        #expect(message.contains("The app hasn't changed the file."))
    }

    @Test("without a file, the banner says where it belongs, and has no button to show it")
    func noFile() throws {
        let banner = ViolationStorageProblemBanner(problem: ViolationStorageProblem(
            databasePath: problem.databasePath, reason: "unable to open database file", fileExists: false
        ))
        let texts = try banner.inspect().findAll(ViewType.Text.self).map { try $0.string() }

        #expect(texts.contains { $0.contains("couldn't make the file /tmp/violations.db. Check that its folder") })
        #expect(!texts.contains { $0.contains("move the file") })
        #expect(throws: (any Error).self) { try banner.inspect().find(button: "Show in Finder") }
    }

    @Test("the button shows the database in Finder")
    func showInFinder() throws {
        var shown: [URL] = []
        let banner = ViolationStorageProblemBanner(problem: problem) { shown.append($0) }

        try banner.inspect().find(button: "Show in Finder").tap()

        #expect(shown == [problem.databasePath])
    }

    @Test("the banner is above every section, but only when the app can't use its database", arguments: [true, false])
    func aboveEverySection(isDamaged: Bool) throws {
        let folder = TestTempDirectory.make("ViolationStorageProblemBanner")
        defer { try? FileManager.default.removeItem(at: folder) }
        let database = folder.appendingPathComponent("violations.db")
        if isDamaged {
            try String(repeating: "This is no database. ", count: 100)
                .write(to: database, atomically: true, encoding: .utf8)
        }
        let workspace = folder.appendingPathComponent("App", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        try "let value = 1\n".write(
            to: workspace.appendingPathComponent("File.swift"), atomically: true, encoding: .utf8
        )
        let container = DependencyContainer(
            swiftLintCLI: MockSwiftLintCLIActor(),
            cacheManager: CacheManager.createForTesting(),
            violationDatabasePath: database,
            userDefaults: IsolatedUserDefaults.create(for: "ViolationStorageProblemBanner-\(isDamaged)")
        )
        container.onboardingManager.hasCompletedOnboarding = true
        try container.workspaceManager.openWorkspace(at: workspace)

        for section in AppSection.allCases {
            let banners = SectionBanners(
                selection: section,
                storageProblem: container.violationStorageProblem,
                workspaceManager: container.workspaceManager,
                ruleRegistry: container.ruleRegistry
            )
            let shown = try banners.inspect().findAll(ViolationStorageProblemBanner.self)
            #expect(shown.count == (isDamaged ? 1 : 0), "\(section)")
            // The project has no .swiftlint.yml, so another banner is there either way.
            #expect(try banners.inspect().findAll(ConfigRecommendationView.self).count == 1, "\(section)")
        }
    }
}
