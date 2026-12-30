import Foundation
import Gherkin
import LintStudioCore
import SwiftLintRuleStudioCore

/// Violations: what the app stores from each analysis of the project, and the marks the user puts on it.
extension RuleStudioWorld {
    /// The app, started with the project open unless it is running already.
    private func app() throws -> RunningApp {
        try requireNothingRefused()
        try requireRunning()
        if let runningApp { return runningApp }
        let started = try launch()
        try openProject()
        return started
    }

    /// The app opens only a folder with a Swift project in it.
    private func openProject() throws {
        try files.write("// swift-tools-version: 6.0\n", to: "Package.swift")
        try open(files.project.lastPathComponent)
    }

    private func workspace(in app: RunningApp) throws -> Workspace {
        guard let workspace = app.workspaces.currentWorkspace else {
            throw StepFailure("The app has no project open.")
        }
        return workspace
    }

    /// `When the user opens the project, and the app runs SwiftLint`. SwiftLint goes by the project's files, as in Rule
    /// Audit, and by the .swiftlint.yml as it is each time it runs.
    func openProjectRunningSwiftLint() throws {
        guard runningApp == nil else {
            throw StepFailure("The app is running already: this step starts it.")
        }
        guard !swiftFiles.isEmpty else {
            throw StepFailure("The project has no Swift files, so SwiftLint has nothing to lint.")
        }
        let swiftLint = try StandInSwiftLint(swiftFiles: swiftFiles, rules: requireKnownRules())
        swiftLint.lintsProject = true
        try launch().run(swiftLint, now: .fixed(now))
        try openProject()
    }

    /// Why the last analysis that the app started failed, or nil if it didn't.
    func analysisFailure() async throws -> String? {
        try await app().waitForSwiftLint()
    }

    /// `When the user analyzes the project, and SwiftLint reports …`. Nil is a SwiftLint that fails.
    func analyze(reporting report: [ReportedViolation]?) async throws {
        let app = try app()
        let workspace = try workspace(in: app)
        let swiftLint = StandInSwiftLint(swiftFiles: [], rules: [])
        swiftLint.report = try report.map { report in
            try writeCode(of: report)
            return try JSONSerialization.data(withJSONObject: report.map { $0.json(in: files) })
        }
        let analyzer = WorkspaceAnalyzer(
            swiftLintCLI: swiftLint,
            violationStorage: app.storage,
            fileTracker: FileTracker(),
            remoteConfigFetches: app.workspaces.remoteConfigFetches,
            now: .fixed(now)
        )
        do {
            let result = try await analyzer.analyze(workspace: workspace, configPath: workspace.configPath)
            guard report != nil else {
                throw StepFailure("The analysis finished, though SwiftLint failed.")
            }
            app.warningThresholdError = result.warningThresholdError
        } catch WorkspaceAnalyzerError.analysisFailed where report == nil {
            // The app goes on showing what it has.
            return
        }
    }

    /// Writes the files the violations are in, since the app reads the lines of code. A line the feature doesn't give
    /// is one that no other line is like, and that stays as it is from one report to the next.
    private func writeCode(of report: [ReportedViolation]) throws {
        let places = report.compactMap { violation in violation.place.map { (place: $0, code: violation.code) } }
        for (file, found) in Dictionary(grouping: places, by: \.place.file) {
            var lines = (1...max(found.map(\.place.line).max() ?? 1, 1)).map { "// Line \($0)" }
            for (line, sameLine) in Dictionary(grouping: found, by: \.place.line) {
                let code = Set(sameLine.compactMap(\.code))
                guard line > 0, code.count < 2 else {
                    throw StepFailure("\(file):\(line) can't be \(code.sorted().joined(separator: " and ")).")
                }
                lines[line - 1] = code.first ?? lines[line - 1]
            }
            try files.write(lines.joined(separator: "\n") + "\n", to: file)
        }
    }

    /// Every violation the app has of the project, by file, line, column and rule.
    func storedViolations() async throws -> [(place: ViolationPlace, violation: Violation)] {
        let app = try app()
        try await app.waitForSwiftLint()
        return try await app.storage
            .fetchViolations(filter: .all, workspaceId: workspace(in: app).id)
            .map { (ViolationPlace($0, in: files), $0) }
            .sorted { first, second in
                let left = (first.place.file, first.place.line, first.place.column ?? 0, first.violation.ruleID)
                let right = (second.place.file, second.place.line, second.place.column ?? 0, second.violation.ruleID)
                return left < right
            }
    }

    /// The one violation of `rule` at `place`, for a step that marks it.
    private func violation(of rule: String, at place: ViolationPlace) async throws -> Violation {
        let found = try await storedViolations().filter { $0.violation.ruleID == rule && place.holds($0.place) }
        guard let first = found.first else {
            throw StepFailure("Violations lists no \(rule) at \(place.text).")
        }
        guard found.count == 1 else {
            throw StepFailure(
                "Violations lists \(found.count) of \(rule) at \(place.text): the step has to give the column too."
            )
        }
        return first.violation
    }

    /// `When the user suppresses …`.
    func suppress(_ rule: String, at place: ViolationPlace, reason: String) async throws {
        let violation = try await violation(of: rule, at: place)
        try await app().storage.suppressViolations([violation.id], reason: reason)
    }

    /// `When the user marks … as resolved`.
    func resolve(_ rule: String, at place: ViolationPlace) async throws {
        let violation = try await violation(of: rule, at: place)
        try await app().storage.resolveViolations([violation.id])
    }

    /// `When the user unsuppresses …`. The app offers this only for a suppressed one.
    func unsuppress(_ rule: String, at place: ViolationPlace) async throws {
        let violation = try await violation(of: rule, at: place)
        guard violation.suppressed else {
            throw StepFailure("The \(rule) at \(place.text) isn't suppressed, so the app has no Unsuppress for it.")
        }
        try await app().storage.unsuppressViolations([violation.id])
    }

    /// `When the user reopens …`. The app offers this only for a resolved one.
    func reopen(_ rule: String, at place: ViolationPlace) async throws {
        let violation = try await violation(of: rule, at: place)
        guard violation.resolvedAt != nil else {
            throw StepFailure("The \(rule) at \(place.text) isn't resolved, so the app has no Reopen for it.")
        }
        try await app().storage.reopenViolations([violation.id])
    }

    /// The Dashboard's Errors and Warnings tiles.
    func dashboardCounts() async throws -> (errors: String, warnings: String) {
        let app = try app()
        try await app.waitForSwiftLint()
        guard try await app.storage.hasAnalysis(of: workspace(in: app).id) else { return ("—", "—") }
        let open = try await storedViolations().map(\.violation).filter(\.isOpen)
        return (
            String(open.count { $0.severity == .error }),
            String(open.count { $0.severity == .warning })
        )
    }

    /// Rule Detail's Current Violations.
    func ruleDetailCount(of rule: String) async throws -> String {
        let app = try app()
        try await app.waitForSwiftLint()
        let identifier = try workspace(in: app).id
        guard try await app.storage.hasAnalysis(of: identifier) else { return "Not analyzed yet" }
        return try await String(app.storage.getViolationCount(filter: .current(of: rule), workspaceId: identifier))
    }

    /// SwiftLint's message in the red banner, or nil when there is none.
    func warningThresholdBanner() throws -> String? {
        try app().warningThresholdError
    }

    /// `When the user quits the app and opens the project again`.
    func relaunch() throws {
        _ = try app()
        try quit()
        try start()
        try openProject()
    }

    /// `When the user opens … other projects, then this one again`.
    func openOtherProjects(_ count: Int) throws {
        _ = try app()
        for number in 1...count {
            try files.write("// swift-tools-version: 6.0\n", to: "../Other\(number)/Package.swift")
            try open("Other\(number)")
        }
        try openProject()
    }
}
