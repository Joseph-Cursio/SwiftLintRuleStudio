//
//  ViolationSourceTests.swift
//  SwiftLintRuleStudioTests
//
//  The lines of code that violations are in, and their fingerprints
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ViolationSourceTests {
    private func violation(line: Int) -> Violation {
        Violation(ruleID: "force_cast", filePath: "A.swift", line: line, severity: .error, message: "Force cast")
    }

    @Test("A file saved after the lint started isn't taken for the text SwiftLint saw")
    func leavesOutFileSavedDuringLint() async throws {
        let folder = TestTempDirectory.make("fingerprints")
        defer { try? FileManager.default.removeItem(at: folder) }
        let lintStart = Date.now
        let file = folder.appendingPathComponent("A.swift")
        try "let a = 1".write(to: file, atomically: true, encoding: .utf8)
        func fingerprint() async -> String? {
            await ViolationSource.fingerprinting([violation(line: 1)], in: folder, lintedSince: lintStart)
                .first?.lineFingerprint
        }

        #expect(await fingerprint() == nil)
        try FileManager.default.setAttributes(
            [.modificationDate: lintStart.addingTimeInterval(-60)], ofItemAtPath: file.path
        )
        #expect(await fingerprint() != nil)
    }

    @Test("Lines have the numbers SwiftLint gives them")
    func numbersLines() throws {
        let folder = TestTempDirectory.make("lines")
        defer { try? FileManager.default.removeItem(at: folder) }
        try "one\r\ntwo\nth\u{2028}ree\u{C}".write(
            to: folder.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8
        )

        let lines = try #require(ViolationSource.lines(of: "A.swift", in: folder))

        // SwiftLint 0.65.1 counts a Windows line ending as two lines, and doesn't end one at the others.
        #expect(lines == ["one", "", "two", "th\u{2028}ree\u{C}"])
    }

    @Test("An analysis tells lines of code apart, but not by their indentation")
    func fingerprintsLines() async throws {
        let folder = TestTempDirectory.make("fingerprints")
        defer { try? FileManager.default.removeItem(at: folder) }
        try "let a = 1\n    let a = 1 \nlet b = 1".write(
            to: folder.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8
        )
        let missing = Violation(ruleID: "todo", filePath: "B.swift", line: 1, severity: .warning, message: "")
        let violations = (1...4).map { violation(line: $0) } + [missing]

        let fingerprints = await ViolationSource.fingerprinting(violations, in: folder, lintedSince: .now)
            .map(\.lineFingerprint)

        #expect(fingerprints[0] != nil)
        #expect(fingerprints[0] == fingerprints[1])
        #expect(fingerprints[2] != nil)
        #expect(fingerprints[2] != fingerprints[0])
        // A line the file doesn't have, and a file that isn't there.
        #expect(fingerprints[3...].allSatisfy { $0 == nil })
    }
}
