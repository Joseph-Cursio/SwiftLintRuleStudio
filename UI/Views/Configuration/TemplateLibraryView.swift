//
//  TemplateLibraryView.swift
//  SwiftLintRuleStudio
//
//  View for browsing and selecting configuration templates
//

import SwiftLintRuleStudioCore
import SwiftUI

/// Row view for a single template in the list
private struct TemplateListRow: View {
    let template: ConfigurationTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: template.projectType.icon)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Text(template.name)
                    .font(.headline)
                    .lineLimit(1)

                if template.isBuiltIn {
                    Text("Built-in")
                        .font(.caption2)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.2))
                        .foregroundStyle(.blue)
                        .clipShape(.rect(cornerRadius: 4))
                }
            }

            Text(template.description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 8) {
                CodingStyleBadge(style: template.codingStyle)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Template detail sections

/// The template's name, icon and summary.
private struct TemplateDetailHeader: View {
    let template: ConfigurationTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: template.projectType.icon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(template.name)
                        .font(.title2)
                        .fontWeight(.semibold)

                    HStack(spacing: 8) {
                        Text(template.projectType.rawValue)
                            .foregroundStyle(.secondary)
                        CodingStyleBadge(style: template.codingStyle)
                    }
                }
            }

            Text(template.description)
                .foregroundStyle(.secondary)
        }
    }
}

/// What the template's coding style means.
///
/// Takes the style rather than the template, so a change to any other field leaves it alone.
private struct TemplateCodingStyleSection: View {
    let codingStyle: ConfigurationTemplate.CodingStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About \(codingStyle.rawValue) Style")
                .font(.headline)

            Text(codingStyle.description)
                .foregroundStyle(.secondary)
        }
    }
}

/// Badge showing the coding style
struct CodingStyleBadge: View {
    let style: ConfigurationTemplate.CodingStyle

    var body: some View {
        Text(style.rawValue)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(styleColor.opacity(0.2))
            .foregroundStyle(styleColor)
            .clipShape(.rect(cornerRadius: 4))
    }

    private var styleColor: Color {
        switch style {
        case .strict: return .red
        case .balanced: return .blue
        case .lenient: return .green
        }
    }
}

/// Detail view for a selected template
private struct TemplateDetailView: View {
    let template: ConfigurationTemplate
    let onApply: ((ConfigurationTemplate) -> Void)?

    @State private var showYAML = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                TemplateDetailHeader(template: template)
                Divider()
                TemplateCodingStyleSection(codingStyle: template.codingStyle)
                Divider()
                yamlPreviewSection
                applyButtonSection
            }
            .padding()
        }
    }

    @ViewBuilder
    private var yamlPreviewSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Configuration Preview")
                    .font(.headline)

                Spacer()

                Button {
                    showYAML.toggle()
                } label: {
                    Label(
                        showYAML ? "Hide YAML" : "Show YAML",
                        systemImage: showYAML ? "chevron.up" : "chevron.down"
                    )
                    .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if showYAML {
                // As tall as the text: the pane scrolls up and down already, and a lower limit would cut the text off.
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(template.yamlContent)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize()
                        .padding()
                }
                .background(Color(NSColor.textBackgroundColor))
                .clipShape(.rect(cornerRadius: 8))
            }
        }
    }

    @ViewBuilder
    private var applyButtonSection: some View {
        if let onApply {
            Divider()

            Button {
                onApply(template)
            } label: {
                Label("Apply This Template…", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .help("Shows what it changes in your .swiftlint.yml before anything is saved")
            .accessibilityIdentifier("TemplateApplyButton")
        }
    }
}

/// Says that the template was applied, and where the file it replaced went.
private struct TemplateAppliedBanner: View {
    let note: String

    var body: some View {
        Label {
            Text(note)
        } icon: {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityIdentifier("TemplateAppliedBanner")
    }
}

/// The templates, and the one picked. Applying one previews what it changes first.
///
/// An `HSplitView`, as in Version History: the window's own `NavigationSplitView` holds this screen, and one inside
/// another would bring a second sidebar.
struct TemplateLibraryView: View {
    @State private var viewModel: TemplateLibraryViewModel

    init(templateManager: ConfigurationTemplateManagerProtocol, configPath: URL?) {
        self.init(viewModel: TemplateLibraryViewModel(templateManager: templateManager, configPath: configPath))
    }

    init(viewModel: TemplateLibraryViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                filterBar
                Divider()
                templateList
            }
            .frame(minWidth: 280, idealWidth: 320, maxWidth: 420, maxHeight: .infinity)

            detail
                .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Template Library")
        .searchable(text: Bindable(viewModel).searchText, prompt: "Search templates")
        .holdsUnsavedChange(viewModel, saved: .first)
        .sheet(item: Bindable(viewModel).diff) { diff in
            ConfigDiffPreviewView(
                diff: diff,
                ruleName: ".swiftlint.yml",
                note: viewModel.note,
                configPath: viewModel.configPath,
                onSave: viewModel.apply,
                onCancel: viewModel.cancel,
                showsSave: viewModel.previewRewritesConfig
            )
        }
        .alert("Couldn't Apply the Template", isPresented: TestGuard.alertBinding(errorShown)) {
            Button("OK") { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Project Type", selection: Bindable(viewModel).projectType) {
                Text("All Projects").tag(nil as ConfigurationTemplate.ProjectType?)
                ForEach(viewModel.projectTypes, id: \.self) { projectType in
                    Text(projectType.rawValue).tag(projectType as ConfigurationTemplate.ProjectType?)
                }
            }
            .accessibilityIdentifier("TemplateProjectTypePicker")

            Picker("Coding Style", selection: Bindable(viewModel).codingStyle) {
                Text("All Styles").tag(nil as ConfigurationTemplate.CodingStyle?)
                ForEach(ConfigurationTemplate.CodingStyle.allCases, id: \.self) { style in
                    Text(style.rawValue).tag(style as ConfigurationTemplate.CodingStyle?)
                }
            }
            .accessibilityIdentifier("TemplateCodingStylePicker")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var templateList: some View {
        List(selection: Bindable(viewModel).selection) {
            templateSection("Built-in Templates", viewModel.builtInTemplates)
            templateSection("Your Templates", viewModel.userTemplates)
        }
        .listStyle(.inset)
        .accessibilityIdentifier("TemplateList")
        .overlay {
            if viewModel.builtInTemplates.isEmpty, viewModel.userTemplates.isEmpty {
                ContentUnavailableView(
                    "No Templates",
                    systemImage: "doc.text",
                    description: Text("No templates match your filters")
                )
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let template = viewModel.selectedTemplate {
            VStack(spacing: 0) {
                if let note = viewModel.appliedNote {
                    TemplateAppliedBanner(note: note)
                        .padding([.horizontal, .top])
                }
                TemplateDetailView(template: template, onApply: previewAction)
                    .id(template.id)
            }
        } else {
            ContentUnavailableView(
                "Select a Template",
                systemImage: "doc.text",
                description: Text("Choose a template to see its details")
            )
        }
    }

    /// Without a project there is no file to apply a template to, so the button isn't there.
    private var previewAction: ((ConfigurationTemplate) -> Void)? {
        guard viewModel.canApply else { return nil }
        return { viewModel.preview($0) }
    }

    private var errorShown: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )
    }

    @ViewBuilder
    private func templateSection(_ title: String, _ templates: [ConfigurationTemplate]) -> some View {
        if !templates.isEmpty {
            SwiftUI.Section(title) {
                ForEach(templates) { template in
                    TemplateListRow(template: template)
                        .tag(template.id)
                }
            }
        }
    }
}

#Preview("Template Library") {
    TemplateLibraryView(templateManager: ConfigurationTemplateManager(), configPath: nil)
        .frame(width: 900, height: 600)
}

#Preview("Template Detail") {
    TemplateDetailView(
        template: BuiltInTemplates.iOSStrict
    ) { _ in }
    .frame(width: 500, height: 600)
}
