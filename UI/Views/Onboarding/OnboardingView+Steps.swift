import SwiftLintRuleStudioCore
import SwiftUI

extension OnboardingView {
    // MARK: - Progress Indicator
    var progressIndicator: some View {
        HStack(spacing: 8) {
            ForEach(OnboardingManager.OnboardingStep.allCases.filter { $0 != .complete }, id: \.rawValue) { step in
                let isCompleted = step.rawValue <= onboardingManager.currentStep.rawValue
                Circle()
                    .fill(isCompleted ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 8, height: 8)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        // The dots are color-only; give VoiceOver the step count instead.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(progressAccessibilityLabel)
    }

    private var progressAccessibilityLabel: String {
        let steps = OnboardingManager.OnboardingStep.allCases.filter { $0 != .complete }
        let current = min(onboardingManager.currentStep.rawValue + 1, steps.count)
        return "Step \(current) of \(steps.count)"
    }

    // MARK: - Steps
    var welcomeStep: some View {
        VStack(spacing: 24) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: iconSizeLarge))
                .foregroundStyle(.blue)
                .symbolEffect(.bounce, value: onboardingManager.currentStep)
                .accessibilityHidden(true)

            Text("Welcome to \(Bundle.main.appDisplayName)")
                .font(.system(size: headingFontSize, weight: .bold))
                .accessibilityIdentifier("OnboardingWelcomeTitle")

            Text("A powerful tool for managing and configuring SwiftLint rules in your Swift projects.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            welcomeFeatures
        }
        .padding(.vertical, 40)
    }

    /// The SwiftLint step, showing `status`; Check Again runs `onCheckAgain`.
    func swiftLintCheckStep(status: SwiftLintStatus, onCheckAgain: @escaping () -> Void) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: iconSizeStandard))
                .foregroundStyle(status.isReady ? .green : .orange)
                .accessibilityHidden(true)

            Text(Self.stepTitle(for: status))
                .font(.system(size: subheadingFontSize, weight: .bold))

            Group {
                switch status {
                case .builtIn(let version):
                    builtInStatus(version: version)

                case .checking:
                    checkingStatus

                case let .installed(path, version):
                    installedStatus(path: path, version: version)

                case let .unusable(path, reason):
                    unusableStatus(path: path, reason: reason, onCheckAgain: onCheckAgain)

                case .notInstalled:
                    notInstalledStatus(onCheckAgain: onCheckAgain)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.vertical, 40)
    }

    private static func stepTitle(for status: SwiftLintStatus) -> String {
        if case .builtIn = status {
            return "SwiftLint Is Built into Rule Explorer"
        }
        return "SwiftLint Installation"
    }

    var workspaceSelectionStep: some View {
        // WorkspaceSelectionView brings its own icon, title and subtitle; a second
        // header here stacked two near-identical titles and overflowed the step.
        WorkspaceSelectionView(workspaceManager: workspaceManager)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var completeStep: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: iconSizeLarge))
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: onboardingManager.currentStep)
                .accessibilityHidden(true)

            Text("You're All Set!")
                .font(.system(size: headingFontSize, weight: .bold))

            Text("""
            \(Bundle.main.appDisplayName) is ready to use. Start by browsing rules or inspecting \
            violations in your workspace.
            """)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .padding(.vertical, 40)
    }

    // MARK: - SwiftLint Status

    private var welcomeFeatures: some View {
        VStack(alignment: .leading, spacing: 16) {
            featureRow(
                icon: "list.bullet.rectangle",
                title: "Browse Rules",
                description: "Explore all available SwiftLint rules with detailed documentation"
            )
            featureRow(
                icon: "exclamationmark.triangle",
                title: "Inspect Violations",
                description: "View and manage code violations in your workspace"
            )
            featureRow(
                icon: "gearshape",
                title: "Configure Rules",
                description: "Enable, disable, and customize rules with live preview"
            )
        }
        .padding(.horizontal, 40)
        .padding(.top, 8)
    }

    private func builtInStatus(version: String?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            featureRow(
                icon: "shippingbox",
                title: version.map { "SwiftLint \($0) included" } ?? "SwiftLint included",
                description: "Runs inside the app, so there's nothing else to install."
            )
            featureRow(
                icon: "doc.badge.gearshape",
                title: "Uses your configuration",
                description: "Your project's .swiftlint.yml is read and applied as usual."
            )
            featureRow(
                icon: "info.circle",
                title: "SourceKit rules",
                description: """
                Rules that depend on SourceKit aren't checked here, \
                but you can still add them to your configuration.
                """
            )
        }
        .padding(.horizontal, 40)
    }

    private var checkingStatus: some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(1.2)
            Text("Checking for SwiftLint installation...")
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private func installedStatus(path: URL?, version: String?) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: iconSizeMedium))
                .foregroundStyle(.green)
                .accessibilityHidden(true)

            Text("SwiftLint is installed")
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 8) {
                if let version { infoRow(label: "Version", value: version) }
                if let path { infoRow(label: "Path", value: path.path) }
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .clipShape(.rect(cornerRadius: 8))
        }
    }

    private func unusableStatus(path: URL, reason: String, onCheckAgain: @escaping () -> Void) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: iconSizeMedium))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            Text("SwiftLint Doesn't Run")
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 8) {
                infoRow(label: "Path", value: path.path)
                Text(reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .clipShape(.rect(cornerRadius: 8))
            .padding(.horizontal, 40)

            checkAgainButton(action: onCheckAgain)
        }
    }

    private func checkAgainButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Check Again", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
    }

    private func notInstalledStatus(onCheckAgain: @escaping () -> Void) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: iconSizeMedium))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            Text("SwiftLint Not Found")
                .font(.title2)
                .fontWeight(.semibold)

            Text("SwiftLint Rule Studio requires SwiftLint to be installed on your system.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            installationOptions

            checkAgainButton(action: onCheckAgain)
        }
    }

    private var installationOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Installation Options:")
                .font(.headline)

            installationOption(
                method: "Homebrew",
                command: "brew install swiftlint",
                description: "Recommended for most users"
            )

            installationOption(
                method: "Mint",
                command: "mint install realm/SwiftLint",
                description: "Swift package manager"
            )

            installationOption(
                method: "Direct Download",
                command: "https://github.com/realm/SwiftLint/releases",
                description: "Download from GitHub"
            )
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
        .padding(.horizontal, 40)
    }
}
