//
//  ViolationSourceTests.swift
//  SwiftLintRuleStudioTests
//
//  The lines of code that violations are in
//

import Foundation
@testable import SwiftLintRuleStudioCore
import SwiftLintRuleStudioCoreTestSupport
import Testing

struct ViolationSourceTests {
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
}
