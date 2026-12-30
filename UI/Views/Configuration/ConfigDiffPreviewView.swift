//
//  ConfigDiffPreviewView.swift
//  SwiftLintRuleStudio
//
//  View for previewing configuration changes before saving
//

import LintStudioUI
import SwiftLintRuleStudioCore
import SwiftUI

/// The preview's title and standing explanation.
///
/// Reads nothing. `ConfigDiffPreviewView` re-renders on the summary/full toggle and on the
/// copy-feedback flag, and neither changes these two lines.
private struct ConfigDiffHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Preview Configuration Changes")
                .font(.headline)
            Text("Review the changes that will be made to your .swiftlint.yml file")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

/// Something the diff can't show by itself, such as the rules a change leaves out.
private struct ConfigDiffNote: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.callout)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("ConfigDiffNote")
    }
}

struct ConfigDiffPreviewView: View {
    let diff: YAMLConfigurationEngine.ConfigDiff
    let ruleName: String
    let note: String?
    /// The configuration a save writes, to say so when that is a link to a shared file.
    let configPath: URL?
    let onSave: () -> Void
    let onCancel: () -> Void

    var isInline: Bool = false
    var beforeLabel: String = "Before"
    var afterLabel: String = "After"
    var beforeColor: Color = .red
    var afterColor: Color = .green
    var addedLabel: String = "Rules to be Added"
    var removedLabel: String = "Rules to be Removed"
    var modifiedLabel: String = "Rules to be Modified"
    var saveLabel: String = "Save Changes"
    var cancelLabel: String = "Cancel"
    var showsSave = true

    @State private var selectedView: DiffViewMode = .summary
    @State private var showCopiedFeedback = false
    @Environment(\.ruleRegistry) private var ruleRegistry

    enum DiffViewMode {
        case summary
        case full
    }

    init(
        diff: YAMLConfigurationEngine.ConfigDiff,
        ruleName: String,
        note: String? = nil,
        configPath: URL? = nil,
        onSave: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        selectedView: DiffViewMode = .summary,
        isInline: Bool = false,
        beforeLabel: String = "Before",
        afterLabel: String = "After",
        addedLabel: String = "Rules to be Added",
        removedLabel: String = "Rules to be Removed",
        modifiedLabel: String = "Rules to be Modified",
        saveLabel: String = "Save Changes",
        cancelLabel: String = "Cancel",
        showsSave: Bool = true
    ) {
        self.diff = diff
        self.ruleName = ruleName
        self.note = note
        self.configPath = configPath
        self.onSave = onSave
        self.onCancel = onCancel
        self.isInline = isInline
        self.beforeLabel = beforeLabel
        self.afterLabel = afterLabel
        self.beforeColor = .red
        self.afterColor = .green
        self.addedLabel = addedLabel
        self.removedLabel = removedLabel
        self.modifiedLabel = modifiedLabel
        self.saveLabel = saveLabel
        self.cancelLabel = cancelLabel
        self.showsSave = showsSave
        self._selectedView = State(initialValue: selectedView)
    }

    var body: some View {
        if isInline {
            inlineBody
        } else {
            modalBody
        }
    }

    private var modalBody: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ConfigDiffHeader()
                Divider()
                if let note {
                    ConfigDiffNote(text: note)
                    Divider()
                }
                if showsSave, SharedConfigNotice.text(for: configPath) != nil {
                    SharedConfigNotice(configPath: configPath)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                    Divider()
                }
                diffContent
                Divider()
                diffActions
            }
            .frame(width: 700, height: 500)
            .toolbar { diffToolbar }
        }
    }

    private var inlineBody: some View {
        VStack(spacing: 0) {
            inlineToolbar
            Divider()
            diffContent
            Divider()
            diffActions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var inlineToolbar: some View {
        HStack {
            Picker("View", selection: $selectedView) {
                Text("Summary").tag(DiffViewMode.summary)
                Text("Full Diff").tag(DiffViewMode.full)
            }
            .pickerStyle(.segmented)
            // The segments say what they are; a visible "View" label only wrapped in the 200pt.
            .labelsHidden()
            .frame(width: 200)

            Spacer()

            Button {
                copyForPR()
            } label: {
                Label(
                    showCopiedFeedback ? "Copied!" : "Copy for PR",
                    systemImage: showCopiedFeedback ? "checkmark" : "doc.on.doc"
                )
            }
            .disabled(showCopiedFeedback)
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var diffContent: some View {
        if selectedView == .summary {
            summaryView
        } else {
            // Inlined rather than named: the property was a one-line alias for a `View` the app
            // already declares, so the identity boundary this rule asks for is the
            // `UnifiedDiffContentView` value itself. Wrapping it in a second struct would have
            // produced one whose body is this same call.
            UnifiedDiffContentView(
                before: Self.text(diff.before),
                after: Self.text(diff.after),
                beforeLabel: beforeLabel,
                afterLabel: afterLabel
            )
        }
    }

    /// `yaml` for the diff view, which takes a Windows line ending for two.
    static func text(_ yaml: String) -> String {
        yaml.replacingOccurrences(of: "\r\n", with: "\n")
    }

    private var diffActions: some View {
        HStack {
            Button(cancelLabel) { onCancel() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            if showsSave {
                Button(saveLabel) { onSave() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding()
    }

    @ToolbarContentBuilder
    private var diffToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Picker("View", selection: $selectedView) {
                Text("Summary").tag(DiffViewMode.summary)
                Text("Full Diff").tag(DiffViewMode.full)
            }
            .pickerStyle(.segmented)

            Button {
                copyForPR()
            } label: {
                Label(
                    showCopiedFeedback ? "Copied!" : "Copy for PR",
                    systemImage: showCopiedFeedback ? "checkmark" : "doc.on.doc"
                )
            }
            .disabled(showCopiedFeedback)
        }
    }

    private var summaryView: some View {
        ConfigDiffSummaryView(
            diff: diff,
            addedLabel: addedLabel,
            removedLabel: removedLabel,
            modifiedLabel: modifiedLabel
        )
    }

    private func copyForPR() {
        // Same shape as `ConfigDiff.toMarkdown`: a stateless formatter, constructed to answer
        // one question. `copyToClipboard` is the only effect and it is the point of the button.
        // swiftprojectlint:disable:next direct-instantiation
        let generator = PRCommentGenerator()
        let markdown = generator.generateMarkdown(from: diff.knowing(ruleRegistry.rules))
        generator.copyToClipboard(markdown)

        showCopiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            showCopiedFeedback = false
        }
    }
}

#Preview {
    let diff = YAMLConfigurationEngine.ConfigDiff(
        addedRules: ["new_rule"],
        removedRules: [],
        modifiedRules: ["force_cast"],
        before: "rules:\n  force_cast: error",
        after: "rules:\n  force_cast: warning\n  new_rule: error"
    )

    return ConfigDiffPreviewView(
        diff: diff,
        ruleName: "Test Rule",
        onSave: {},
        onCancel: {}
    )
}
