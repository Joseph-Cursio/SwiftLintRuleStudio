//
//  DashboardView.swift
//  SwiftLintRuleStudio
//
//  Summary of the open workspace: rule and violation counts above the
//  configuration health report.
//

import SwiftLintRuleStudioCore
import SwiftUI

/// One count in the row across the top of the Dashboard.
private struct DashboardStatTile: View {
    let title: String
    let value: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title2)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}

struct DashboardView: View {
    /// Shows a recommended preset's rules in the rule browser.
    let onReviewPreset: (RulePreset) -> Void

    @Environment(\.dependencies) private var dependencies
    @Environment(\.ruleRegistry) private var ruleRegistry
    @State private var viewModel: DashboardViewModel?

    /// Reload when the workspace changes, when rules finish loading, or when the workspace
    /// gains or loses its `.swiftlint.yml`. Edits to the config arrive by notification.
    private struct ReloadKey: Equatable {
        let workspaceID: UUID?
        let ruleCount: Int
        let configFileMissing: Bool
    }

    private var reloadKey: ReloadKey {
        ReloadKey(
            workspaceID: dependencies.workspaceManager.currentWorkspace?.id,
            ruleCount: ruleRegistry.rules.count,
            configFileMissing: dependencies.workspaceManager.configFileMissing
        )
    }

    var body: some View {
        content
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await reload() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .help("Recalculate the dashboard")
                    .accessibilityIdentifier("DashboardRefreshButton")
                }
            }
            .task(id: reloadKey) { await reload() }
            // An analysis that finishes counts as one, and brings new violations too.
            .onConfigurationChange {
                Task { await reload() }
            }
    }

    @ViewBuilder
    private var content: some View {
        if dependencies.workspaceManager.currentWorkspace == nil {
            ContentUnavailableView {
                Label("No Workspace Open", systemImage: "chart.bar")
            } description: {
                Text("Open a workspace to see its rules, violations and configuration health.")
            }
        } else if ruleRegistry.rules.isEmpty || viewModel?.stats == nil {
            ProgressView("Loading\u{2026}")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let viewModel, let stats = viewModel.stats {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    statTiles(stats)
                    notes(for: viewModel)
                }
                .padding()

                Divider()

                if let report = viewModel.report {
                    ConfigHealthScoreView(report: report) { presetID in
                        if let preset = RulePresets.preset(for: presetID) {
                            onReviewPreset(preset)
                        }
                    }
                } else {
                    Spacer()
                }
            }
        }
    }

    private func statTiles(_ stats: DashboardStats) -> some View {
        // As in Rule Detail, a count that isn't current has no color.
        let isCurrent = dependencies.automaticAnalysis.state == .idle
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            DashboardStatTile(
                title: "Rules enabled",
                value: stats.enabledRules.map { "\($0) of \(stats.totalRules)" } ?? Self.unknown
            )
            DashboardStatTile(title: "Opt-in rules enabled", value: Self.display(stats.enabledOptInRules))
            DashboardStatTile(
                title: "Errors",
                value: Self.display(stats.errors),
                tint: Self.tint(stats.errors, .red, isCurrent: isCurrent)
            )
            DashboardStatTile(
                title: "Warnings",
                value: Self.display(stats.warnings),
                tint: Self.tint(stats.warnings, .orange, isCurrent: isCurrent)
            )
        }
    }

    /// Shown in place of a count the Dashboard doesn't have.
    private static let unknown = "\u{2014}"

    private static func display(_ count: Int?) -> String {
        count.map(String.init) ?? unknown
    }

    private static func tint(_ count: Int?, _ color: Color, isCurrent: Bool) -> Color {
        guard isCurrent else { return .secondary }
        return (count ?? 0) > 0 ? color : .primary
    }

    /// What the errors and warnings are of, or why there are none.
    static func violationsNote(hasCounts: Bool, analysis: AutomaticAnalysis.State) -> String {
        switch (hasCounts, analysis) {
        case (false, .idle):
            "This workspace hasn't been analyzed yet. Open Violations to analyze it."

        case (false, .running):
            "SwiftLint is running. The errors and warnings show when it finishes."

        case (false, .failed):
            "This workspace hasn't been analyzed yet, as the analysis failed. Open Violations to see why."

        case (true, .idle):
            "Errors and warnings are open violations from the last analysis."

        case (true, .running):
            "SwiftLint is running. Until it finishes, the errors and warnings are from before."

        case (true, .failed):
            "The last analysis failed, so the errors and warnings are from before. Open Violations to see why."
        }
    }

    @ViewBuilder
    private func notes(for viewModel: DashboardViewModel) -> some View {
        let hasCounts = viewModel.stats?.errors != nil
        let analysis = dependencies.automaticAnalysis.state
        let violationsNote = Self.violationsNote(hasCounts: hasCounts, analysis: analysis)
        if hasCounts, analysis == .idle {
            Text(violationsNote)
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            Label(violationsNote, systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if !viewModel.hasConfigFile {
            Label(
                "This workspace has no .swiftlint.yml, so the health score reflects SwiftLint's defaults.",
                systemImage: "info.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        if let errorMessage = viewModel.errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private func reload() async {
        guard let workspace = dependencies.workspaceManager.currentWorkspace,
              !ruleRegistry.rules.isEmpty else { return }
        let model = viewModel ?? DashboardViewModel(
            analyzer: dependencies.configurationHealthAnalyzer,
            violationStorage: dependencies.violationStorage
        ) { configPath in
            // The view model reads the config through the protocol; this is where the
            // production engine is chosen, the same way RuleDetailView does.
            // swiftprojectlint:disable:next direct-instantiation
            YAMLConfigurationEngine(configPath: configPath)
        }
        viewModel = model
        await model.load(rules: ruleRegistry.rules, workspace: workspace)
    }
}
