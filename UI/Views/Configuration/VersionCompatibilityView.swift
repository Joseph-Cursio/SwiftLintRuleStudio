//
//  VersionCompatibilityView.swift
//  SwiftLintRuleStudio
//
//  View for checking SwiftLint version compatibility
//

import SwiftLintCLISeam
import SwiftLintRuleStudioCore
import SwiftUI

// MARK: - Compatibility sections

/// The prompt shown before a check has run. Fixed text.
private struct CompatibilityEmptyState: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.shield")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Click \"Check\" to analyze your configuration compatibility")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

struct VersionCompatibilityView: View {
    @State private var viewModel: VersionCompatibilityViewModel

    init(
        checker: VersionCompatibilityCheckerProtocol,
        swiftLintCLI: SwiftLintCLIProtocol,
        configPath: URL?
    ) {
        _viewModel = State(initialValue: VersionCompatibilityViewModel(
            checker: checker,
            swiftLintCLI: swiftLintCLI,
            configPath: configPath
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection

                if viewModel.isChecking {
                    ProgressView("Checking compatibility...")
                        .frame(maxWidth: .infinity)
                        .padding()
                } else if let error = viewModel.error {
                    ConfigErrorCard(error: error)
                } else if let report = viewModel.report {
                    reportSection(report)
                } else {
                    CompatibilityEmptyState()
                }
            }
            .padding()
        }
        .navigationTitle("Version Compatibility")
        .holdsUnsavedChange(viewModel.preview, saved: .first)
        .previewsConfigChange(viewModel.preview, configPath: viewModel.configPath) { viewModel.error = $0 }
        .onAppear {
            viewModel.checkCompatibility()
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("SwiftLint Version")
                    .font(.headline)
                if let version = viewModel.currentVersion {
                    Text(version)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.blue)
                } else {
                    Text("Not detected")
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button("Check") {
                viewModel.checkCompatibility()
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isChecking)
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
    }

    private func reportSection(_ report: CompatibilityReport) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Summary badge
            summaryBadge(report)

            if !report.removedRules.isEmpty {
                removedRulesSection(report.removedRules)
            }

            if !report.deprecatedRules.isEmpty {
                deprecatedRulesSection(report.deprecatedRules)
            }

            if !report.renamedRules.isEmpty {
                SharedConfigNotice(configPath: viewModel.configPath)

                renamedRulesSection(
                    report.renamedRules,
                    onFix: { viewModel.previewRenaming($0) },
                    onFixAll: { viewModel.previewAllFixes() }
                )
            }

            if !report.availableNewRules.isEmpty {
                newRulesAvailableSection(report.availableNewRules)
            }
        }
    }

    @ViewBuilder
    private func summaryBadge(_ report: CompatibilityReport) -> some View {
        if report.hasIssues {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("\(report.totalIssueCount) issue\(report.totalIssueCount == 1 ? "" : "s") found")
                    .fontWeight(.semibold)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.1))
            .clipShape(.rect(cornerRadius: 8))
        } else {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityHidden(true)
                Text("No compatibility issues found")
                    .fontWeight(.semibold)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.green.opacity(0.1))
            .clipShape(.rect(cornerRadius: 8))
        }
    }
}
