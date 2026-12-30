@testable import SwiftLintRuleStudio
import SwiftLintRuleStudioCore
import Testing

/// What the Dashboard says about its errors and warnings while SwiftLint runs, or once it has failed (issue #390).
@MainActor
struct DashboardViolationsNoteTests {
    private func note(_ analysis: AutomaticAnalysis.State, hasCounts: Bool) -> String {
        DashboardView.violationsNote(hasCounts: hasCounts, analysis: analysis)
    }

    @Test("counts are the last analysis's, or from before one that runs or failed")
    func withCounts() {
        #expect(note(.idle, hasCounts: true) == "Errors and warnings are open violations from the last analysis.")
        #expect(note(.running, hasCounts: true).contains("from before"))
        #expect(note(.failed("No disk space"), hasCounts: true).contains("The last analysis failed"))
    }

    @Test("without counts, it sends the user to Violations unless SwiftLint is running already (issue #402)")
    func withoutCounts() {
        #expect(note(.idle, hasCounts: false).contains("Open Violations to analyze it"))
        #expect(!note(.running, hasCounts: false).contains("Open Violations"))
        #expect(note(.failed("No disk space"), hasCounts: false).contains("Open Violations to see why"))
    }
}
