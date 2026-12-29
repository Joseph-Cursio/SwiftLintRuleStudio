import LintStudioUI
import SwiftLintRuleStudioCore
import SwiftUI

/// The spinner, and the file count when the backend reports one, while an analysis runs.
///
/// Reads the progress from the view model itself rather than being handed it, so a progress
/// update — one per linted file — redraws this view alone, not the filters and summary cards
/// above it.
private struct AnalyzingWorkspaceView: View {
    let viewModel: ViolationInspectorViewModel

    var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .progressViewStyle(.circular)

            Text("Analyzing Workspace")
                .font(.title2)
                .fontWeight(.semibold)

            if let progress = viewModel.analysisProgress,
               let totalFiles = progress.totalFiles, totalFiles > 0 {
                Text("Linted \(progress.filesProcessed) of \(totalFiles) files")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                ProgressView(value: progress.progress)
                    .frame(width: 400)
            } else {
                Text("Running SwiftLint to detect violations...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("This may take a few minutes for large projects")
                .font(.caption)
                .foregroundStyle(.secondary)
                .italic()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The inspector's left pane: search and filters, summary cards, and the violations as a table
/// or grouped list. Reads and drives the view model its parent owns.
struct ViolationListPane: View {
    let viewModel: ViolationInspectorViewModel
    let showsSuppressedCount: Bool
    @ScaledMetric(relativeTo: .title) private var iconSizeMedium: CGFloat = 48

    var body: some View {
        violationListView
    }

    private var violationListView: some View {
        VStack(spacing: 0) {
            // Search and Filters
            searchAndFiltersView

            Divider()

            // Without an answer, counts of 0 would read as a clean project.
            if problemInPlaceOfList == nil {
                violationSummaryCards

                Divider()
            }

            if let thresholdError = viewModel.warningThresholdError, !viewModel.isAnalyzing {
                WarningThresholdBanner(message: thresholdError)

                Divider()
            }

            if let problem = viewModel.problem, problemInPlaceOfList == nil, !viewModel.isAnalyzing {
                ViolationListProblemBanner(problem: problem)

                Divider()
            }

            violationList

            if !viewModel.filteredViolations.isEmpty {
                Divider()
                violationStatusBar
            }
        }
    }

    @ViewBuilder private var violationList: some View {
        if viewModel.isAnalyzing {
            analyzingView
        } else if let problemInPlaceOfList {
            ViolationListProblemView(problem: problemInPlaceOfList)
        } else if viewModel.filteredViolations.isEmpty {
            emptyStateView
        } else {
            if viewModel.groupingOption == .ungrouped {
                violationTable
            } else {
                groupedViolationListView
            }
        }
    }

    /// The problem to show where the list would be, when it left nothing to list.
    private var problemInPlaceOfList: ViolationListProblem? {
        viewModel.violations.isEmpty ? viewModel.problem : nil
    }

    var violationSummaryCards: some View {
        HStack(spacing: 8) {
            ViolationSummaryCard(
                title: "TOTAL",
                count: viewModel.violationCount,
                subtitle: "violations",
                color: .primary
            )

            ViolationSummaryCard(
                title: "ERRORS",
                count: viewModel.errorCount,
                subtitle: "must fix",
                color: .red
            )

            ViolationSummaryCard(
                title: "WARNINGS",
                count: viewModel.warningCount,
                subtitle: "should fix",
                color: .orange
            )

            if showsSuppressedCount {
                ViolationSummaryCard(
                    title: "SUPPRESSED",
                    count: viewModel.suppressedCount,
                    subtitle: "hidden",
                    color: .secondary
                )
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    var violationStatusBar: some View {
        HStack(spacing: 16) {
            Text("\(viewModel.violationCount) violations across \(viewModel.uniqueFiles.count) files")
                .foregroundStyle(.secondary)

            if viewModel.violationCount != viewModel.violations.count {
                Divider().frame(height: 12)
                Text("Showing \(viewModel.violationCount) of \(viewModel.violations.count) (filtered)")
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if !viewModel.selectedViolationIds.isEmpty {
                Text("\(viewModel.selectedViolationIds.count) selected")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor))
    }

    var analyzingView: some View {
        AnalyzingWorkspaceView(viewModel: viewModel)
    }

    var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: iconSizeMedium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text("No Violations")
                .font(.title2)
                .fontWeight(.semibold)

            Text("No violations match your current filters.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !viewModel.searchText.isEmpty ||
                !viewModel.selectedRuleIDs.isEmpty ||
                !viewModel.selectedSeverities.isEmpty {
                Button("Clear Filters") {
                    viewModel.clearFilters()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var groupedViolationListView: some View {
        List(selection: Bindable(viewModel).selectedViolationIds) {
            let grouped = groupViolations(viewModel.filteredViolations, by: viewModel.groupingOption)
            let maxGroupCount = grouped.values.map(\.count).max() ?? 1

            ForEach(orderedGroupKeys(for: grouped, option: viewModel.groupingOption), id: \.self) { groupKey in
                let groupCount = grouped[groupKey]?.count ?? 0
                SwiftUI.Section {
                    ForEach(grouped[groupKey] ?? [], id: \.id) { violation in
                        ViolationListItem(violation: violation)
                            .tag(violation.id)
                    }
                } header: {
                    ViolationGroupHeader(
                        title: groupKey,
                        count: groupCount,
                        maxCount: maxGroupCount
                    )
                }
            }
        }
        .listStyle(.sidebar)
    }

    func orderedGroupKeys(
        for grouped: [String: [Violation]],
        option: ViolationGroupingOption
    ) -> [String] {
        switch option {
        case .ungrouped:
            return grouped.keys.sorted()

        case .severity:
            let preferredOrder = ["Error", "Warning"]
            let ordered = preferredOrder.filter { grouped[$0] != nil }
            let remaining = grouped.keys.filter { !preferredOrder.contains($0) }
                .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            return ordered + remaining

        case .file, .rule:
            return grouped.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
    }

    func groupViolations(_ violations: [Violation], by option: ViolationGroupingOption) -> [String: [Violation]] {
        switch option {
        case .ungrouped:
            return ["All": violations]

        case .file:
            return Dictionary(grouping: violations) { $0.filePath }

        case .rule:
            return Dictionary(grouping: violations) { $0.ruleID }

        case .severity:
            return Dictionary(grouping: violations) { $0.severity.rawValue.capitalized }
        }
    }

    private var violationTable: some View {
        Table(
            viewModel.filteredViolations,
            selection: Bindable(viewModel).selectedViolationIds,
            sortOrder: Bindable(viewModel).tableSortOrder
        ) {
            TableColumn("Severity", value: \.severity.rawValue) { violation in
                Text(violation.severity.rawValue.capitalized)
                    .foregroundStyle(violation.severity == .error ? .red : .orange)
            }
            .width(min: 60, ideal: 70, max: 80)

            TableColumn("File", value: \.filePath) { violation in
                Text(URL(fileURLWithPath: violation.filePath).lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            TableColumn("Line", value: \.line) { violation in
                Text("\(violation.line)")
                    .monospacedDigit()
            }
            .width(min: 40, ideal: 50, max: 60)

            TableColumn("Rule ID", value: \.ruleID)
                .width(min: 80, ideal: 120, max: 180)
        }
        .onChange(of: viewModel.tableSortOrder) { _, _ in
            viewModel.sortFilteredViolations()
        }
    }
}
