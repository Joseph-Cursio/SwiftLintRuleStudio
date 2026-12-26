//
//  ConfigMapView.swift
//  SwiftLintRuleStudio
//
//  The Config Map: a sparse tree of the workspace's nested .swiftlint.yml files
//  on the left, and the effective resolved config (with per-rule "set by"
//  attribution) for the selected folder on the right.
//

import SwiftLintCLISeam
import SwiftLintRuleStudioCore
import SwiftUI

struct ConfigMapView: View {
    @State private var viewModel: ConfigMapViewModel
    private let ruleKinds: RuleKinds

    init(
        workspacePath: URL?,
        ruleKinds: RuleKinds,
        remoteConfigFetches: RemoteConfigFetches,
        mutualReferences: MutualReferences
    ) {
        self.ruleKinds = ruleKinds
        _viewModel = State(initialValue: ConfigMapViewModel(
            workspacePath: workspacePath,
            ruleKinds: ruleKinds,
            remoteConfigFetches: remoteConfigFetches,
            mutualReferences: mutualReferences
        ))
    }

    // Test seam: inject a pre-built view model.
    init(viewModel: ConfigMapViewModel, ruleKinds: RuleKinds = .unknown) {
        self.ruleKinds = ruleKinds
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .navigationTitle("Config Map")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: viewModel.load) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .help("Reload the configuration map")
                    .accessibilityIdentifier("ConfigMapRefreshButton")
                }
            }
            .onAppear { viewModel.load() }
            .onConfigurationChange(perform: viewModel.refresh)
            // The view model is made once, and the rules can finish loading after it.
            .onChange(of: ruleKinds) { _, newValue in
                viewModel.update(ruleKinds: newValue)
            }
    }

    @ViewBuilder
    private var content: some View {
        if !viewModel.hasWorkspace {
            ContentUnavailableView(
                "No Workspace",
                systemImage: "folder.badge.questionmark",
                description: Text("Open a project to map its SwiftLint configs.")
            )
        } else if viewModel.treeRows.isEmpty, !viewModel.isLoading {
            ContentUnavailableView(
                "No SwiftLint Configs",
                systemImage: "doc.text.magnifyingglass",
                description: Text("This project has no .swiftlint.yml files.")
            )
        } else {
            HSplitView {
                treeList
                    .frame(minWidth: 240, idealWidth: 300)
                inspector
                    .frame(minWidth: 320, idealWidth: 480)
            }
        }
    }

    private var treeList: some View {
        List(selection: Bindable(viewModel).selectedRowID) {
            // The rows are folders, each named for the folder its config sits in.
            Section("Folders with .swiftlint.yml") {
                ForEach(viewModel.treeRows) { row in
                    ConfigTreeRowView(row: row)
                }
            }
        }
        .onChange(of: viewModel.selectedRowID) { _, newValue in
            if let newValue {
                viewModel.select(rowID: newValue)
            }
        }
        .accessibilityIdentifier("ConfigMapTreeList")
    }

    @ViewBuilder
    private var inspector: some View {
        if let display = viewModel.resolvedDisplay {
            VStack(spacing: 0) {
                if !viewModel.conflicts.isEmpty {
                    CustomRuleConflictBanner(conflicts: viewModel.conflicts)
                }
                ResolvedConfigInspectorView(display: display)
            }
        } else {
            Text("Select a config to inspect")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
