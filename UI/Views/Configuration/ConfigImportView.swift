//
//  ConfigImportView.swift
//  SwiftLintRuleStudio
//
//  View for importing SwiftLint configs from URLs
//

import SwiftLintRuleStudioCore
import SwiftUI

// MARK: - Import sections

/// The confirmation banner. Fixed text, so it depends on nothing.
private struct ImportSuccessBanner: View {
    var body: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("Configuration imported successfully!")
                .fontWeight(.semibold)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
    }
}

/// The fetched file, whole: a long one scrolls up and down, and a wide one sideways.
///
/// The outer scroll view lets the text be as tall as it is. In one that only scrolls sideways, the text is cut off
/// to fit the box.
struct FetchedYAMLBox: View {
    let yaml: String

    var body: some View {
        ScrollView {
            ScrollView(.horizontal) {
                Text(yaml)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .padding()
            }
        }
        .frame(maxHeight: 200)
        .background(Color(NSColor.textBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
    }
}

struct ConfigImportView: View {
    @State private var viewModel: ConfigImportViewModel

    init(importService: ConfigImportServiceProtocol, configPath: URL?) {
        _viewModel = State(initialValue: ConfigImportViewModel(
            importService: importService,
            configPath: configPath
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                urlInputSection
                importModeSection

                if viewModel.isFetching {
                    ProgressView("Fetching configuration...")
                        .frame(maxWidth: .infinity)
                        .padding()
                } else if let error = viewModel.error {
                    ConfigErrorCard(error: error)
                }

                if viewModel.importComplete {
                    ImportSuccessBanner()
                }

                if let preview = viewModel.preview {
                    previewSection(preview)
                }
            }
            .padding()
        }
        .navigationTitle("Import Configuration")
        .holdsUnsavedChange(viewModel)
    }

    // MARK: - Sections

    private var urlInputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Import from URL")
                .font(.headline)

            HStack {
                TextField("https://...", text: Bindable(viewModel).urlString)
                    .textFieldStyle(.roundedBorder)

                Button("Fetch") {
                    viewModel.fetchPreview()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.urlString.isEmpty || viewModel.isFetching)
            }

            Text("Supports GitHub raw URLs, Gist URLs, or any HTTPS URL to a .swiftlint.yml")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
    }

    private var importModeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Import Mode")
                .font(.headline)

            Picker("Mode", selection: Bindable(viewModel).importMode) {
                Text("Merge (imported rules override conflicts)").tag(ImportMode.merge)
                Text("Replace (replace entire config)").tag(ImportMode.replace)
            }
            .pickerStyle(.radioGroup)
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
    }

    private func previewSection(_ preview: ConfigImportPreview) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            previewHeader(preview)

            // Show fetched YAML
            fetchedYAMLSection(preview)

            // Show the chosen mode's diff if available
            if let diff = viewModel.diff, diff.hasChanges {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Changes from Current Config")
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    RuleChangeSummary(diff: diff)
                }
            }

            SharedConfigNotice(configPath: viewModel.configPath)

            // Apply button
            Button("Apply Import") {
                viewModel.applyImport()
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.isImporting || viewModel.importComplete)
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
    }

    private func fetchedYAMLSection(_ preview: ConfigImportPreview) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Fetched Configuration")
                .font(.subheadline)
                .fontWeight(.semibold)

            FetchedYAMLBox(yaml: preview.fetchedYAML)
        }
    }

    @ViewBuilder
    private func previewHeader(_ preview: ConfigImportPreview) -> some View {
        HStack {
            Text("Preview")
                .font(.headline)
            Spacer()
            if preview.validationErrors.isEmpty {
                Label("Valid", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label("\(preview.validationErrors.count) warning(s)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }

        if !preview.validationErrors.isEmpty {
            ForEach(preview.validationErrors, id: \.self) { warning in
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(warning)
                        .font(.caption)
                }
            }
        }
    }
}
