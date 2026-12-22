//
//  RuleListItem.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import LintStudioUI
import SwiftLintRuleStudioCore
import SwiftUI

/// Marks a rule whose edits aren't saved, as they are kept when another rule is selected. A view of its own, so
/// that an edit redraws this and not the whole row.
struct UnsavedEditsTag: View {
    let ruleId: String
    let unsavedChanges: UnsavedChanges

    var body: some View {
        if unsavedChanges.hasEdits(toRule: ruleId) {
            Label {
                Text("Unsaved changes")
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
            }
            .font(.caption2)
            .help("Select the rule to save or discard its changes")
            .accessibilityIdentifier("RuleUnsavedChangesTag")
        }
    }
}

struct RuleListItem: View {
    let rule: Rule
    @Environment(\.appCapabilities) private var capabilities: Set<AppCapability>
    @Environment(\.dependencies) private var dependencies: DependencyContainer

    private var notLintedReason: UnmeasurableReason? {
        rule.notLintedReason(capabilities: capabilities)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Status: a filled check when the rule is on in this configuration, an
            // empty circle when it's off, whether it's a default or an opt-in rule.
            // The shape carries the state (colour only reinforces it), and VoiceOver
            // reads it from the label.
            Image(systemName: rule.isEnabled ? "checkmark.circle.fill" : "circle")
                .font(.body)
                .foregroundStyle(rule.isEnabled ? Color.green : Color.secondary)
                .help(rule.isEnabled ? "Enabled in this configuration" : "Disabled in this configuration")
                .accessibilityLabel(rule.isEnabled ? "Enabled" : "Disabled")
                .accessibilityIdentifier("RuleStatusSymbol")

            VStack(alignment: .leading, spacing: 4) {
                // Rule name and identifier
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(rule.name)
                        .font(.headline)
                        .lineLimit(1)

                    Text(rule.id)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                // Description
                Text(rule.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                // Category badge and opt-in tag. On/off is the status symbol's job;
                // this row says what kind of rule it is. The tag stays neutral so
                // orange keeps meaning "warning" across the app.
                tagsRow
            }

            Spacer()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var tagsRow: some View {
        HStack(spacing: 8) {
            CategoryBadge(
                category: rule.category,
                color: RuleCategoryColors.color(for: rule.category)
            )

            if rule.isOptIn {
                Label("Opt-In", systemImage: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("SwiftLint runs this rule only when a configuration enables it")
            }

            if let notLintedReason {
                Label("Not checked in this app", systemImage: "nosign")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help(notLintedReason.notCheckedHelp)
                    .accessibilityIdentifier("RuleNotCheckedTag")
            }

            UnsavedEditsTag(ruleId: rule.id, unsavedChanges: dependencies.workspaceManager.unsavedChanges)
        }
    }
}

#Preview {
    List {
        RuleListItem(rule: previewRule(
            id: "force_cast",
            name: "Force Cast",
            description: "Force casts should be avoided.",
            category: .lint,
            isOptIn: false
        ))
        RuleListItem(rule: previewRule(
            id: "opt_in_rule",
            name: "Opt-In Rule",
            description: "This is an opt-in rule that must be explicitly enabled.",
            category: .style,
            isOptIn: true
        ))
    }
    .frame(width: 400, height: 200)
}

/// A rule for the preview, with everything but what the row shows left empty. A default rule
/// is shown on and an opt-in rule off, so the preview has one of each.
private func previewRule(
    id: String,
    name: String,
    description: String,
    category: RuleCategory,
    isOptIn: Bool
) -> Rule {
    Rule(
        id: id,
        name: name,
        description: description,
        category: category,
        isOptIn: isOptIn,
        severity: nil,
        parameters: nil,
        triggeringExamples: [],
        nonTriggeringExamples: [],
        documentation: nil,
        isEnabled: !isOptIn,
        supportsAutocorrection: false,
        minimumSwiftVersion: nil,
        defaultSeverity: nil,
        markdownDocumentation: nil
    )
}
