import SwiftLintRuleStudioCore
import SwiftUI

extension RuleDetailView {
    func configurationView(model: RuleDetailViewModel, isSimulating: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Configuration")
                .font(.headline)

            VStack(alignment: .leading, spacing: 16) {
                // Enable toggle on the left, save-flow buttons on the right.
                // Each save-flow button is always visible but enables itself
                // only when there's a pending change to act on, so the user
                // can see at a glance what actions exist.
                HStack {
                    Toggle("Enable this rule", isOn: Binding(
                        get: { model.isEnabled },
                        set: { model.updateEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                    .accessibilityIdentifier("RuleDetailEnableToggle")

                    Spacer()

                    saveFlowButtons(model: model)
                }
                .frame(maxWidth: .infinity)

                // Honest disclosure: analyzer rules (every edition) and SourceKit
                // rules (sandboxed edition) can still be written to .swiftlint.yml
                // (the toggle stays live so the config remains portable) but won't
                // be evaluated by the in-app linter here.
                notLintedNotice

                linkedSettingsNotice(model: model)

                parametersSection(model: model)

                unsavedChangesNotice(model: model)

                // Simulate button
                simulateSection(isSimulating: isSimulating)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(NSColor.controlBackgroundColor))
            .clipShape(.rect(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private func saveFlowButtons(model: RuleDetailViewModel) -> some View {
        let hasPendingChanges = model.pendingChanges != nil

        Button {
            model.cancelChanges()
        } label: {
            Label("Discard", systemImage: "arrow.uturn.backward")
        }
        .buttonStyle(.bordered)
        .help("Revert unsaved changes back to the workspace YAML values")
        .disabled(!hasPendingChanges || model.isSaving)
        .accessibilityIdentifier("RuleDetailDiscardChangesButton")

        Button {
            saveConfigurationAction()
        } label: {
            if model.isSaving {
                ProgressView()
                    .scaleEffect(0.7)
            } else {
                Label("Save\u{2026}", systemImage: "checkmark")
            }
        }
        .buttonStyle(.borderedProminent)
        .help("Shows what changes in your .swiftlint.yml before anything is saved")
        .disabled(!hasPendingChanges || model.isSaving)
        .accessibilityIdentifier("RuleDetailSaveButton")
    }

    /// `analysis` says whether the count is of the rules as they are now.
    func violationsCountView(
        state: RuleViolationCount.State,
        analysis: AutomaticAnalysis.State = .idle
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Current Violations")
                .font(.headline)

            switch state {
            case .loading:
                ProgressView()
                    .scaleEffect(0.8)

            case .notAnalyzed:
                Text(analysis == .running ? "SwiftLint is running\u{2026}" : "Not analyzed yet")
                    .font(.body)
                    .foregroundStyle(.secondary)
                if case .failed = analysis {
                    countNote("The analysis failed. Open Violations to see why.")
                }

            case .loaded(let violationCount):
                violationCountRow(violationCount, isCurrent: analysis == .idle)
                switch analysis {
                case .idle:
                    EmptyView()

                case .running:
                    countNote("From before. SwiftLint is running\u{2026}")

                case .failed:
                    countNote("From before, as the last analysis failed. Open Violations to see why.")
                }

            case .failed(let message):
                Text(message)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func countNote(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("RuleDetailViolationCountNote")
    }

    /// A count that isn't current has no color: a green 0 would say that the rule is clean.
    private func violationCountRow(_ violationCount: Int, isCurrent: Bool) -> some View {
        let color: Color = violationCount > 0 ? .orange : .green
        return HStack(spacing: 8) {
            Text("\(violationCount)")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(isCurrent ? color : .secondary)

            Text(violationCount == 1 ? "violation" : "violations")
                .font(.body)
                .foregroundStyle(.secondary)

            if violationCount > 0 {
                Text("in current workspace")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    var relatedRulesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Related Rules")
                .font(.headline)

            let related = relatedRules
            if related.isEmpty {
                Text("No related rules found")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .italic()
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(related.prefix(5), id: \.id) { relatedRule in
                        relatedRuleRow(relatedRule)
                    }

                    if related.count > 5 {
                        Text("+ \(related.count - 5) more")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .italic()
                    }
                }
            }
        }
    }

    var swiftEvolutionView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Swift Evolution")
                .font(.headline)

            let links = extractSwiftEvolutionLinks(from: rule.markdownDocumentation ?? "")
            if links.isEmpty {
                Text("No Swift Evolution proposals linked")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .italic()
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(links, id: \.self) { link in
                        Link(destination: link) {
                            HStack(alignment: .center, spacing: 8) {
                                Image(systemName: "link")
                                    .font(.caption)
                                    .accessibilityHidden(true)
                                Text(link.absoluteString)
                                    .font(.body)
                                    .foregroundStyle(.blue)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    private func relatedRuleRow(_ relatedRule: Rule) -> some View {
        Button {
            // Navigate to related rule - would need navigation handling
        } label: {
            HStack(alignment: .center, spacing: 8) {
                Text(relatedRule.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func simulateSection(isSimulating: Bool) -> some View {
        if dependencies.workspaceManager.currentWorkspace != nil {
            Divider()

            Button {
                simulateRule()
            } label: {
                HStack {
                    if isSimulating {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "chart.bar.fill")
                            .accessibilityHidden(true)
                    }
                    Text("Simulate Impact")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isSimulating)
            .accessibilityIdentifier("RuleDetailSimulateButton")
        }
    }

    @ViewBuilder
    private func unsavedChangesNotice(model: RuleDetailViewModel) -> some View {
        if model.pendingChanges != nil {
            Divider()

            HStack {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("You have unsaved changes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            SharedConfigNotice(configPath: dependencies.workspaceManager.currentWorkspace?.configPath)
        }
    }

    @ViewBuilder
    private func parametersSection(model: RuleDetailViewModel) -> some View {
        if model.isEnabled, let parameters = rule.parameters, !parameters.isEmpty {
            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text("Parameters")
                    .font(.headline)

                RuleParameterEditor(
                    parameters: parameters,
                    values: Bindable(model).parameterValues
                )
            }
        }
    }

    @ViewBuilder
    private var notLintedNotice: some View {
        if let notLintedReason = rule.notLintedReason(capabilities: capabilities) {
            notice(notLintedReason.notCheckedNotice, systemImage: "nosign")
                .accessibilityIdentifier("RuleDetailNotCheckedNotice")
        }
    }

    /// Says that the settings shown aren't in the file a save writes.
    @ViewBuilder
    private func linkedSettingsNotice(model: RuleDetailViewModel) -> some View {
        if model.isEnabled, let source = model.linkedSource {
            notice(source.settingsNotice, systemImage: "link")
                .accessibilityIdentifier("RuleDetailLinkedSettingsNotice")
        }
    }

    private func notice(_ text: String, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
