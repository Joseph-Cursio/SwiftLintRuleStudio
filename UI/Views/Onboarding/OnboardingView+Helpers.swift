import SwiftLintCLISeam
import SwiftLintRuleStudioCore
import SwiftUI

extension OnboardingView {
    // MARK: - Helper Views
    func featureRow(icon: String, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.blue)
                .frame(width: 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label + ":")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline)
                .fontWeight(.medium)
                .textSelection(.enabled)
        }
    }

    func installationOption(method: String, command: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(method)
                .font(.headline)

            Text(command)
                .font(.system(.body, design: .monospaced))
                .padding(8)
                .background(Color(NSColor.textBackgroundColor))
                .clipShape(.rect(cornerRadius: 4))
                .textSelection(.enabled)

            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Navigation Buttons
    /// Back and the forward button; Next waits while the SwiftLint check runs.
    func navigationButtons(isCheckingSwiftLint: Bool) -> some View {
        HStack {
            if onboardingManager.currentStep != .welcome {
                Button("Back") {
                    onboardingManager.previousStep()
                }
                .buttonStyle(.bordered)
            }

            Spacer()

            forwardButton(isCheckingSwiftLint: isCheckingSwiftLint)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - SwiftLint Check
    /// Where SwiftLint is: built in, installed where the app can run it, or not found.
    @MainActor
    func detectSwiftLint() async -> SwiftLintStatus {
        // Sandboxed / in-process edition: SwiftLint is linked in, not detected on
        // disk. There is no external binary or path to report, so show the bundled
        // version and skip the path probing (which the sandbox would block anyway).
        if !capabilities.contains(.detectInstalledSwiftLint) {
            let version = try? await swiftLintCLI.getVersion()
            return .builtIn(version)
        }

        let path = try? await swiftLintCLI.detectSwiftLintPath()
        do {
            // Without a path this goes by the shell's `PATH`, as the rest of the app does.
            return .installed(path, try await swiftLintCLI.getVersion())
        } catch {
            return path.map { .unusable($0, error.localizedDescription) } ?? .notInstalled
        }
    }

    /// The button that moves onboarding on: Complete, Get Started or Next, by step.
    @ViewBuilder
    private func forwardButton(isCheckingSwiftLint: Bool) -> some View {
        if onboardingManager.currentStep == .workspaceSelection {
            // Show "Complete" button if workspace is selected
            if workspaceManager.currentWorkspace != nil {
                Button("Complete") {
                    onboardingManager.nextStep() // Move to complete step
                }
                .buttonStyle(.borderedProminent)
            } else {
                // Show disabled button with helpful text
                VStack(spacing: 4) {
                    Button("Select a Workspace") {
                        // This shouldn't be clickable, but just in case
                    }
                    .buttonStyle(.bordered)
                    .disabled(true)
                    Text("Choose a directory to continue")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else if onboardingManager.currentStep == .complete {
            Button("Get Started") {
                // Complete onboarding and dismiss
                onboardingManager.completeOnboarding()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("OnboardingGetStartedButton")
        } else {
            Button("Next") {
                onboardingManager.nextStep()
            }
            .buttonStyle(.borderedProminent)
            .disabled(onboardingManager.currentStep == .swiftLintCheck && isCheckingSwiftLint)
            .accessibilityIdentifier("OnboardingNextButton")
        }
    }
}
