//
//  RuleAuditRow.swift
//  SwiftLintRuleStudio
//
//  Individual rule row for the Rule Audit view with proportional bar,
//  affected files, auto-fix indicator, and expandable detail panel
//

import SwiftLintRuleStudioCore
import SwiftUI

// MARK: - Column subviews

/// The category chip.
///
/// `RuleAuditRow` re-renders whenever any of its nine inputs changes — the expansion flag, the
/// selection flag, the file totals, three callbacks. These four columns depend on the entry alone,
/// so as inlined properties they were redrawn every time a neighbouring row was expanded or
/// selected. Each now takes only the values it draws, all of them value types, so SwiftUI compares
/// them equal and skips.
private struct AuditCategoryBadge: View {
    let category: RuleCategory

    /// The shared mapping, not a local one.
    ///
    /// This was a private switch giving `style` purple, `lint` blue, `metrics` green and
    /// `idiomatic` teal — while `RuleCategoryColors`, used by the rule list and the rule detail
    /// header, gives them blue, red, purple and green. Four of five categories disagreed, so the
    /// same rule wore a different badge colour depending on which screen you were looking at.
    private var categoryColor: Color { RuleCategoryColors.color(for: category) }

    var body: some View {
        Text(category.displayName)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(categoryColor.opacity(0.15))
            .foregroundStyle(categoryColor)
            .clipShape(Capsule())
            .frame(width: AuditColumnWidths.category)
    }
}

/// Whether the rule can autocorrect.
private struct AutoFixIndicator: View {
    let supportsAutocorrection: Bool

    var body: some View {
        Group {
            if supportsAutocorrection {
                Text("Yes")
                    .foregroundStyle(.green)
            } else {
                Text("No")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .frame(width: AuditColumnWidths.autoFix)
    }
}

/// Affected files, as a count or a fraction of the workspace — or a dash when there is no
/// count, since "0 / 40" reads as clean.
private struct AffectedFilesDisplay: View {
    let isCurrentlyEnabled: Bool
    let affectedFileCount: Int?
    let totalSwiftFiles: Int

    private var countText: String? {
        guard !isCurrentlyEnabled, let affectedFileCount else { return nil }
        return totalSwiftFiles > 0 ? "\(affectedFileCount) / \(totalSwiftFiles)" : "\(affectedFileCount)"
    }

    var body: some View {
        Group {
            if let countText {
                Text(countText)
            } else {
                Text("—")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .frame(width: AuditColumnWidths.affectedFiles)
    }
}

/// Enabled or disabled, as a chip.
private struct AuditStatusBadge: View {
    let isCurrentlyEnabled: Bool

    var body: some View {
        Group {
            if isCurrentlyEnabled {
                Text("enabled")
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            } else {
                Text("disabled")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color(NSColor.controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
        .font(.caption2)
        .frame(width: AuditColumnWidths.status)
    }
}

struct RuleAuditRow: View {
    let entry: RuleAuditEntry
    let isExpanded: Bool
    let isSelected: Bool
    let totalSwiftFiles: Int
    let maxViolationCount: Int
    let onToggleExpand: () -> Void
    let onToggleSelect: () -> Void
    let onEnable: () -> Void
    @Environment(\.appCapabilities) private var capabilities: Set<AppCapability>

    /// A row expands to show its file breakdown, or — when it has no count — why not.
    private var isExpandable: Bool {
        guard !entry.isCurrentlyEnabled else { return false }
        return (entry.violationCount ?? 0) > 0 || entry.unmeasuredExplanation != nil
    }

    private var isUnavailable: Bool {
        entry.rule.isUnavailableForLinting(capabilities: capabilities)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            mainRow
                .onTapGesture {
                    if isExpandable {
                        onToggleExpand()
                    }
                }
                // Collapse the ~9 columns into one VoiceOver element with a composed
                // summary; expose the interactive columns as named actions instead of
                // separate stops. `.isButton` only when the row can be expanded.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(rowAccessibilityLabel)
                .accessibilityHint(accessibilityHint)
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityActions {
                    if isExpandable {
                        Button(isExpanded ? "Collapse details" : "Expand details", action: onToggleExpand)
                    }
                    if !entry.isCurrentlyEnabled {
                        Button(isSelected ? "Deselect rule" : "Select rule", action: onToggleSelect)
                        Button("Enable rule", action: onEnable)
                    }
                }
            if isExpanded, isExpandable {
                expandedDetail
            }
        }
        .opacity(entry.isCurrentlyEnabled ? 0.5 : 1.0)
    }

    private var accessibilityHint: String {
        guard isExpandable else { return "" }
        return entry.violationCount == nil
            ? "Double tap to see why"
            : "Double tap to expand the file breakdown"
    }

    private var rowAccessibilityLabel: String {
        Self.accessibilityLabel(for: entry, isUnavailable: isUnavailable)
    }

    /// The row's single VoiceOver label. Static so it can be checked without rendering a row
    /// in an edition that lacks SourceKit.
    static func accessibilityLabel(for entry: RuleAuditEntry, isUnavailable: Bool) -> String {
        var parts = [entry.rule.id, entry.rule.description]
        if entry.isCurrentlyEnabled {
            parts.append("already enabled")
        } else {
            if let violationCount = entry.violationCount {
                parts.append("\(violationCount) violations")
            }
            parts.append(entry.effortCategory.label)
            if let explanation = entry.unmeasuredExplanation {
                parts.append(explanation)
            }
        }
        // An explanation already says why there's no count; VoiceOver needn't hear it twice.
        if isUnavailable, entry.unmeasuredExplanation == nil {
            parts.append("not checked in this app")
        }
        return parts.joined(separator: ", ")
    }

    private var mainRow: some View {
        HStack(spacing: AuditColumnWidths.spacing) {
            // Checkbox (disabled for already-enabled rules)
            selectionControl

            // Expand/collapse disclosure
            disclosureControl

            // Rule name + description (flexible column)
            ruleColumn

            // Category badge
            AuditCategoryBadge(category: entry.category)

            // Violations + proportional bar
            violationDisplay

            // Auto-fixable
            AutoFixIndicator(supportsAutocorrection: entry.rule.supportsAutocorrection)

            // Affected files
            AffectedFilesDisplay(
                isCurrentlyEnabled: entry.isCurrentlyEnabled,
                affectedFileCount: entry.affectedFileCount,
                totalSwiftFiles: totalSwiftFiles
            )

            // Status
            AuditStatusBadge(isCurrentlyEnabled: entry.isCurrentlyEnabled)

            // Action
            actionColumn
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    /// Kept inline deliberately.
    ///
    /// Extracting it would hand a child `onEnable`, a closure the row is given rather than one it
    /// makes. Its call site decides whether it captures, and a child holding a capturing closure
    /// was measured to re-render exactly as often as the property it replaced — so there would be
    /// no update to skip. The rule agrees now — its capture gate saw a closure a property creates
    /// and not one it forwards, and this property was one of the thirteen that closing the gap
    /// silenced.
    private var actionColumn: some View {
        Group {
            if !entry.isCurrentlyEnabled {
                Button("Enable", action: onEnable)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.blue)
            } else {
                Text("—")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .frame(width: AuditColumnWidths.action)
    }

    private var violationDisplay: some View {
        Group {
            // Enabled first: a rule enabled from this audit keeps its result, and must look
            // like one that was enabled before it — a dash, not a green count and bar.
            if entry.isCurrentlyEnabled {
                Text("—")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let violationCount = entry.violationCount {
                measuredViolations(violationCount)
            } else {
                // No count, so no number: a 0 here is what "safe to enable" looks like.
                Label(
                    entry.effortCategory == .failed ? "Failed" : "Can't measure",
                    systemImage: entry.effortCategory.iconName
                )
                .font(.caption)
                .foregroundStyle(entry.effortCategory.color)
                .help(entry.unmeasuredExplanation ?? entry.effortCategory.label)
            }
        }
        .frame(width: AuditColumnWidths.violations)
    }

    private func measuredViolations(_ violationCount: Int) -> some View {
        HStack(spacing: 6) {
            Text("\(violationCount)")
                .font(.system(.body, design: .monospaced))
                .fontWeight(.bold)
                .foregroundStyle(entry.effortCategory.color)
                .frame(width: 36, alignment: .trailing)

            // Proportional bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(NSColor.separatorColor))
                        .frame(height: 6)

                    if violationCount > 0 {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(entry.effortCategory.color)
                            .frame(
                                width: barWidth(for: violationCount, in: geometry.size.width),
                                height: 6
                            )
                    }
                }
                .frame(height: geometry.size.height)
            }
            .frame(width: 60, height: 16)
            .accessibilityHidden(true)
        }
    }

    private func barWidth(for violationCount: Int, in totalWidth: CGFloat) -> CGFloat {
        guard maxViolationCount > 0 else { return 0 }
        let proportion = CGFloat(violationCount) / CGFloat(maxViolationCount)
        return max(proportion * totalWidth, 3)
    }

    private var ruleColumn: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(entry.rule.id)
                    .font(.system(.body, design: .monospaced))
                    .fontWeight(.medium)
                    .lineLimit(1)
                if isUnavailable {
                    Image(systemName: "nosign")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .help("Depends on SourceKit, so it isn't checked in this app. "
                            + "You can still add it to your configuration.")
                        .accessibilityLabel("Not checked in this app")
                }
            }
            Text(entry.rule.description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var disclosureControl: some View {
        if isExpandable {
            Button(action: onToggleExpand) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(isExpanded ? "Collapse details" : "Expand details")
            }
            .buttonStyle(.plain)
            .frame(width: AuditColumnWidths.disclosure)
        } else {
            Spacer().frame(width: AuditColumnWidths.disclosure)
        }
    }

    @ViewBuilder
    private var selectionControl: some View {
        if !entry.isCurrentlyEnabled {
            Button(action: onToggleSelect) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? .blue : .secondary)
                    .accessibilityLabel(isSelected ? "Deselect rule" : "Select rule")
            }
            .buttonStyle(.plain)
            .frame(width: AuditColumnWidths.checkbox)
        } else {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.secondary)
                .frame(width: AuditColumnWidths.checkbox)
                .accessibilityLabel("Already enabled")
        }
    }
}
