//
//  ConfigVersionHistoryView.swift
//  SwiftLintRuleStudio
//
//  Timeline view for browsing and restoring configuration version history
//

import AppKit
import SwiftLintRuleStudioCore
import SwiftUI

struct ConfigVersionHistoryView: View {
    @State private var viewModel: ConfigVersionHistoryViewModel

    init(service: ConfigVersionHistoryServiceProtocol, configPath: URL?) {
        _viewModel = State(initialValue: ConfigVersionHistoryViewModel(
            service: service,
            configPath: configPath
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.legacyBackupCount > 0 {
                LegacyBackupsNotice(count: viewModel.legacyBackupCount, onMove: viewModel.moveLegacyBackups)
                Divider()
            }
            if viewModel.backups.isEmpty, !viewModel.isLoading {
                ConfigVersionHistoryEmptyStateView()
            } else {
                HSplitView {
                    ConfigVersionHistoryBackupListView(viewModel: viewModel)
                        .frame(minWidth: 250, idealWidth: 300)

                    ConfigVersionHistoryDiffDetailView(viewModel: viewModel)
                        .frame(minWidth: 300, idealWidth: 500)
                }
            }
        }
        .navigationTitle("Version History")
        .toolbar { toolbarContent }
        .onAppear { viewModel.loadBackups() }
        .alert("Restore Configuration?", isPresented: Bindable(viewModel).showRestoreConfirmation) {
            restoreAlertActions
        } message: {
            restoreAlertMessage
        }
        .alert("Error", isPresented: Bindable(viewModel).showError) {
            Button("OK") { viewModel.error = nil }
        } message: {
            Text(viewModel.error?.localizedDescription ?? "An unknown error occurred.")
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if let folder = viewModel.backupsFolder {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .help("Show the folder where the app keeps this configuration's backups")
                .accessibilityIdentifier("ConfigHistoryShowInFinderButton")
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Button(action: viewModel.loadBackups) {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .help("Reload the list of saved versions")
            .accessibilityIdentifier("ConfigHistoryRefreshButton")
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Keep Last 5") { viewModel.pruneOld(keepCount: 5) }
                Button("Keep Last 10") { viewModel.pruneOld(keepCount: 10) }
                Button("Keep Last 20") { viewModel.pruneOld(keepCount: 20) }
            } label: {
                Label("Prune", systemImage: "trash")
            }
            .help("Delete older saved versions, keeping the most recent")
            .accessibilityIdentifier("ConfigHistoryPruneMenu")
        }
    }

    @ViewBuilder
    private var restoreAlertActions: some View {
        Button("Restore", role: .destructive, action: viewModel.restoreVersion)
        Button("Cancel", role: .cancel) {}
    }

    @ViewBuilder
    private var restoreAlertMessage: some View {
        if let backup = viewModel.backupToRestore {
            Text(
                "This will restore the configuration from \(backup.formattedDate)." +
                " A safety backup of the current configuration will be created first." +
                (SharedConfigNotice.text(for: viewModel.configPath).map { "\n\n" + $0 } ?? "")
            )
        }
    }
}
