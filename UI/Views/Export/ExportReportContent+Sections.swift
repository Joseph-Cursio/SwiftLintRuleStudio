//
//  ExportReportContent+Sections.swift
//  SwiftLintRuleStudio
//
//  Section views for the Export Report screen
//

import LintStudioUI
import SwiftLintRuleStudioCore
import SwiftUI

// MARK: - Format Selection

private struct ExportFormatCard: View {
    let format: ExportFormat
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 8) {
                Image(systemName: format.iconName)
                    .font(.title2)
                    .accessibilityHidden(true)
                Text(format.rawValue)
                    .font(.headline)
                Text(format.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color(NSColor.controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color(NSColor.separatorColor),
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(format.rawValue) format")
    }
}

extension ExportReportContent {
    var formatSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export Format")
                .font(.headline)

            HStack(spacing: 12) {
                ForEach(ExportFormat.allCases) { format in
                    ExportFormatCard(
                        format: format,
                        isSelected: model.selectedFormat == format
                    ) { model.selectedFormat = format }
                }
            }
        }
    }
}

extension ExportReportContent {
    var contentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Include in Report")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Issue summary with counts by severity", isOn: $model.includeSummary)
                Toggle("Detailed issue list grouped by file", isOn: $model.includeDetailedList)
                Toggle("Code snippets for each violation", isOn: $model.includeCodeSnippets)
                    .disabled(model.selectedFormat != .html)
                Toggle("Rule configuration details", isOn: $model.includeRuleConfig)
            }
            .toggleStyle(.checkbox)
        }
    }
}

extension ExportReportContent {
    var outputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Output")
                .font(.headline)

            HStack(spacing: 8) {
                Text("Save to")
                    .foregroundStyle(.secondary)

                TextField("Output path...", text: $model.outputPath)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("ExportReportOutputPath")

                Button("Browse...") {
                    chooseDestination { url in
                        if let url {
                            model.outputPath = url.path
                        }
                    }
                }
            }
        }
    }

    /// Asks where to save the report, and hands over the choice, or `nil` if the user cancels.
    private func chooseDestination(_ onChoice: @escaping @MainActor (URL?) -> Void) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = contentTypesForFormat(model.selectedFormat)
        panel.nameFieldStringValue = defaultFileName()
        panel.canCreateDirectories = true

        if let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first {
            panel.directoryURL = desktopURL
        }

        panel.begin { response in
            onChoice(response == .OK ? panel.url : nil)
        }
    }

    func defaultFileName() -> String {
        let workspaceName = dependencies.workspaceManager.currentWorkspace?.name ?? "workspace"
        let timestamp = ExportFilename.timestamp()
        return "\(workspaceName)-lint-report-\(timestamp).\(model.selectedFormat.fileExtension)"
    }

    private func contentTypesForFormat(_ format: ExportFormat) -> [UTType] {
        switch format {
        case .html: [.html]
        case .json: [.json]
        case .csv: [.commaSeparatedText]
        }
    }
}

extension ExportReportContent {
    var actionSection: some View {
        HStack {
            loadStatus

            Spacer()

            if model.exportComplete {
                Label("Exported!", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.caption)
            }

            Button(savesToTypedPath ? "Export" : "Export...") {
                performExport()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canExport)
            .accessibilityIdentifier("ExportReportButton")
        }
    }

    @ViewBuilder private var loadStatus: some View {
        if model.isLoading {
            ProgressView()
                .scaleEffect(0.8)
            Text("Loading violations...")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let loadError = model.loadError {
            // A count of 0 would read as a clean project.
            Label(loadError, systemImage: "exclamationmark.octagon.fill")
                .foregroundStyle(.red)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("ExportReportLoadError")
        } else if !model.isAnalyzed {
            Label(Self.notAnalyzedNote(dependencies.automaticAnalysis.state), systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("ExportReportNotAnalyzed")
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.violations.count) violations available for export")
                if let outOfDateNote = Self.outOfDateNote(dependencies.automaticAnalysis.state) {
                    Text(outOfDateNote)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ExportReportOutOfDate")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    /// Why there are no violations to export.
    static func notAnalyzedNote(_ analysis: AutomaticAnalysis.State) -> String {
        switch analysis {
        case .idle: "This workspace hasn't been analyzed yet. Open Violations to analyze it."
        case .running: "SwiftLint is running. The violations can be exported when it finishes."
        case .failed: "This workspace hasn't been analyzed yet, as the analysis failed. Open Violations to see why."
        }
    }

    /// Why the violations may not be the project's current ones, if so.
    static func outOfDateNote(_ analysis: AutomaticAnalysis.State) -> String? {
        switch analysis {
        case .idle: nil
        case .running: "They are from before. SwiftLint is running\u{2026}"
        case .failed: "They are from before, as the last analysis failed. Open Violations to see why."
        }
    }

    private var canExport: Bool {
        let hasDestination = !savesToTypedPath || !model.outputPath.isEmpty
        return hasDestination && !model.violations.isEmpty && !model.isExporting
    }

    func setDefaultOutputPath() {
        guard savesToTypedPath, model.outputPath.isEmpty,
              dependencies.workspaceManager.currentWorkspace != nil,
              let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else { return }
        model.outputPath = desktop
            .appendingPathComponent(defaultFileName())
            .path
    }

    func loadViolations() {
        guard let workspace = dependencies.workspaceManager.currentWorkspace else { return }
        model.loadViolations(of: workspace.id, from: dependencies.violationStorage)
    }

    func performExport() {
        guard canExport else { return }

        // Set before the save window opens, so that Export can't open a second one.
        model.isExporting = true
        model.exportComplete = false
        // Kept as they are now: a load, or another workspace, may replace them while the save window is open.
        let violations = model.violations
        let workspace = dependencies.workspaceManager.currentWorkspace

        if savesToTypedPath {
            export(violations, of: workspace, to: URL(fileURLWithPath: model.outputPath))
        } else {
            chooseDestination { url in
                if let url {
                    export(violations, of: workspace, to: url)
                } else {
                    model.isExporting = false
                }
            }
        }
    }

    private func export(_ violations: [Violation], of workspace: Workspace?, to url: URL) {
        Task {
            do {
                try writeReport(on: violations, of: workspace, to: url)

                model.isExporting = false
                model.exportComplete = true

                // Reset after a delay
                try? await Task.sleep(for: .seconds(3))
                model.exportComplete = false
            } catch {
                model.isExporting = false
                model.errorMessage = error.localizedDescription
                model.showError = true
            }
        }
    }

    /// Writes `violations` to `url` in the selected format.
    private func writeReport(on violations: [Violation], of workspace: Workspace?, to url: URL) throws {
        switch model.selectedFormat {
        case .html:
            let html = HTMLReportGenerator.generate(
                options: HTMLReportOptions(
                    violations: violations,
                    workspaceName: workspace?.name ?? "Unknown",
                    workspaceFolder: workspace?.path,
                    // The composition root is where the clock belongs: everything below
                    // this line is a function of what it is handed. Spelled `Date.now`
                    // rather than `.now` on purpose: a leading-dot `.now` has no
                    // syntactic base type, so a linter cannot tell a wall clock from a
                    // monotonic one and deliberately classifies neither. Writing it that
                    // way would move this read somewhere no tool can see it, and a read
                    // reported where it belongs is better than one nothing can find.
                    generatedAt: Date.now,
                    includeSummary: model.includeSummary,
                    includeDetailedList: model.includeDetailedList,
                    includeCodeSnippets: model.includeCodeSnippets,
                    includeRuleConfig: model.includeRuleConfig,
                    ruleRegistry: dependencies.ruleRegistry
                )
            )
            try html.write(to: url, atomically: true, encoding: .utf8)

        case .json:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(violations)
            try data.write(to: url)

        case .csv:
            let csv = CSVReportGenerator.generate(violations: violations)
            try csv.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - Import for UTType

import UniformTypeIdentifiers
