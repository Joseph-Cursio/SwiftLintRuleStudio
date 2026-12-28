//
//  UnsavedChangesQuestionTests.swift
//  SwiftLintRuleStudioTests
//
//  What the app asks when there are unsaved changes
//

@testable import SwiftLintRuleStudio
@testable import SwiftLintRuleStudioCore
import Testing

@MainActor
struct UnsavedChangesQuestionTests {
    @Test("the question names the workspace and its changes")
    func question() {
        #expect(UnsavedChangesAlert.question(about: ["the change being previewed", "Force Cast"], in: "App").hasPrefix(
            "Changes to App aren't saved yet: the change being previewed and Force Cast."
        ))
        #expect(UnsavedChangesAlert.title(for: .openingAnotherWorkspace).contains("another workspace"))
        #expect(UnsavedChangesAlert.title(for: .quitting).contains("quitting"))
    }
}
