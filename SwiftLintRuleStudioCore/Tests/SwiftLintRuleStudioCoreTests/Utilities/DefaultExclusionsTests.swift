//
//  DefaultExclusionsTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for the shared DefaultExclusions utility.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

// Defined at file level to avoid @Test(arguments:) conflict with @MainActor-isolated initializers
enum MergeIdentityCase: CaseIterable, Sendable, CustomTestStringConvertible {
    case nilInput, emptyArray, allDefaults

    var testDescription: String {
        switch self {
        case .nilInput: "nil"
        case .emptyArray: "empty array"
        case .allDefaults: "all defaults"
        }
    }

    var input: [String]? {
        switch self {
        case .nilInput: nil
        case .emptyArray: []
        case .allDefaults: DefaultExclusions.directories
        }
    }
}

@MainActor
struct DefaultExclusionsTests {

    // MARK: - directories

    @Test("directories contains all expected entries")
    func directoriesContainsExpectedEntries() {
        let expected: Set<String> = [
            ".build", "DerivedData", ".git", "Pods",
            "Carthage", ".swiftpm", "node_modules", "Build",
        ]
        #expect(Set(DefaultExclusions.directories) == expected)
    }

    @Test("directories is not empty")
    func directoriesIsNotEmpty() {
        #expect(DefaultExclusions.directories.isEmpty == false)
    }

    // MARK: - excludes(_:)

    @Test("excludes goes by the whole name of the folder itself, not of those it is in", arguments: [
        ("/work/Build", true), ("/work/App/.build", true), ("/work/Build/App", false),
        ("/work/Builds", false), ("/work/build", false),
    ])
    func excludesByName(path: String, excluded: Bool) {
        #expect(DefaultExclusions.excludes(URL(fileURLWithPath: path, isDirectory: true)) == excluded)
    }

    // MARK: - mergedWith(existing:)

    @Test("mergedWith returns full defaults", arguments: MergeIdentityCase.allCases)
    func mergedWithReturnsDefaults(_ mergeCase: MergeIdentityCase) {
        let result = DefaultExclusions.mergedWith(existing: mergeCase.input)
        #expect(result == DefaultExclusions.directories)
    }

    @Test("mergedWith custom entries preserves them and appends missing defaults")
    func mergedWithCustomEntries() throws {
        let existing = ["custom_dir", ".build"]
        let result = DefaultExclusions.mergedWith(existing: existing)

        // existing entries come first, in order
        try #require(result.count >= 2)
        #expect(result[0] == "custom_dir")
        #expect(result[1] == ".build")

        // all defaults are present
        for dir in DefaultExclusions.directories {
            #expect(result.contains(dir), "\(dir) should be present in merged result")
        }

        // no duplicates — .build should appear exactly once
        let buildCount = result.filter { $0 == ".build" }.count
        #expect(buildCount == 1, ".build should not be duplicated")
    }

    @Test("mergedWith preserves user ordering")
    func mergedWithPreservesOrder() throws {
        let existing = ["Pods", "DerivedData", "my_vendor"]
        let result = DefaultExclusions.mergedWith(existing: existing)

        // User entries stay at their positions
        try #require(result.count >= 3)
        #expect(result[0] == "Pods")
        #expect(result[1] == "DerivedData")
        #expect(result[2] == "my_vendor")

        // Remaining defaults follow
        let appended = Array(result.dropFirst(3))
        for dir in DefaultExclusions.directories where !existing.contains(dir) {
            #expect(appended.contains(dir), "\(dir) should be appended after user entries")
        }
    }
}
