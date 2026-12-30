//
//  ConfigRecommendationView.swift
//  SwiftLintRuleStudio
//
//  View component that recommends creating a SwiftLint configuration file
//

import SwiftLintRuleStudioCore
import SwiftUI

private struct ConfigBenefitRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.green)
                .font(.caption)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Recommendation sections

/// The explanatory banner. Fixed text, so it depends on nothing.
private struct RecommendationInfoHeader: View {
    var body: some View {
        HStack {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(.blue)
                .font(.title2)
                .accessibilityLabel("Information")

            VStack(alignment: .leading, spacing: 4) {
                Text("SwiftLint Configuration File Missing")
                    .font(.headline)

                Text("""
                Your workspace doesn't have a `.swiftlint.yml` configuration file.
                Creating one will help you:
                """)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The list of what the recommended config buys. Fixed rows.
private struct RecommendationBenefits: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ConfigBenefitRow(
                icon: "checkmark.circle.fill",
                text: "Exclude third-party code from analysis"
            )
            ConfigBenefitRow(
                icon: "checkmark.circle.fill",
                text: "Customize rule severity and behavior"
            )
            ConfigBenefitRow(
                icon: "checkmark.circle.fill",
                text: "Follow SwiftLint best practices"
            )
        }
        .padding(.leading, 32)
    }
}

struct ConfigRecommendationView: View {
    var workspaceManager: WorkspaceManager
    /// Where this says that it created the file.
    var notifications = NotificationCenter.default
    /// Test-only seam to capture the opened URL without launching a browser.
    /// Production leaves this nil and uses the environment's `openURL`.
    var openURLOverride: ((URL) -> Void)?
    @Environment(\.openURL) private var openURL
    @State private var isCreatingConfig: Bool = false
    @State private var showError: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        if workspaceManager.configFileMissing {
            VStack(alignment: .leading, spacing: 12) {
                RecommendationInfoHeader()
                RecommendationBenefits()
                SharedConfigNotice(configPath: workspaceManager.currentWorkspace?.configPath)
                actionRow
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.blue.opacity(0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.blue.opacity(0.3), lineWidth: 1)
            )
            .alert("Error Creating Config File", isPresented: TestGuard.alertBinding($showError)) {
                Button("OK") {
                    errorMessage = nil
                    showError = false
                }
            } message: {
                Text(errorMessage ?? "Unknown error occurred while creating the configuration file.")
            }
        }
    }

    private var actionRow: some View {
        HStack {
            Button(action: createConfigFile) {
                HStack {
                    if isCreatingConfig {
                        ProgressView()
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "plus.circle.fill")
                            .accessibilityHidden(true)
                    }
                    Text(isCreatingConfig ? "Creating..." : "Create Default Configuration")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isCreatingConfig)

            Button("Learn More") {
                if let url = URL(string: "https://github.com/realm/SwiftLint#configuration") {
                    if let openURLOverride {
                        openURLOverride(url)
                    } else {
                        openURL(url)
                    }
                }
            }
            .buttonStyle(.bordered)
        }
    }

    private func createConfigFile() {
        isCreatingConfig = true

        Task { @MainActor in
            do {
                _ = try workspaceManager.createDefaultConfigFile()
                // The banner goes by itself. The rest of the app reads the new file, and SwiftLint runs with it.
                notifications.post(name: .ruleConfigurationDidChange, object: nil)
            } catch {
                errorMessage = error.localizedDescription
                showError = true
            }

            isCreatingConfig = false
        }
    }
}

#Preview {
    struct Preview: View {
        @State private var workspaceManager = WorkspaceManager()

        var body: some View {
            ConfigRecommendationView(workspaceManager: workspaceManager)
                .padding()
                .frame(width: 600)
                .task {
                    // Simulate missing config by opening a workspace without a config file
                    let tempDir = FileManager.default.temporaryDirectory
                        .appendingPathComponent("PreviewTest", isDirectory: true)
                    try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                    try? workspaceManager.openWorkspace(at: tempDir)
                }
        }
    }

    return Preview()
}
