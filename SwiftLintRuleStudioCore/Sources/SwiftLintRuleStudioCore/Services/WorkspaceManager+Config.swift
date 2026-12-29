//
//  WorkspaceManager+Config.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation
import LintStudioCore

public extension WorkspaceManager {
    /// Check if SwiftLint config file exists for current workspace
    func checkConfigFileExists() {
        guard let workspace = currentWorkspace else {
            configFileMissing = false
            return
        }

        let configPath = workspace.configPath
            ?? workspace.path.appendingPathComponent(".swiftlint.yml")
        configFileMissing = !FileManager.default.fileExists(
            atPath: configPath.path
        )
    }

    /// Re-read the current workspace's `.swiftlint.yml` and record any rule-list problem in
    /// `configRuleListsProblem`, what else keeps SwiftLint from using it in `ignoredConfigProblem`, and the custom
    /// rules for `customRuleConflicts(with:)`. A missing or unreadable file records none: the missing-file banner and
    /// the parse error cover those. Nor has a file SwiftLint rejects any custom rules, as SwiftLint ignores them with
    /// the rest of it. Where it still applies the file by itself, the file's own count.
    func checkConfigRuleLists() {
        configCustomRuleIds = []
        ignoredConfigProblem = nil
        guard let workspace = currentWorkspace else {
            configRuleListsProblem = nil
            return
        }
        let configPath = workspace.configPath
            ?? workspace.path.appendingPathComponent(".swiftlint.yml")
        guard let config = try? YAMLConfigurationEngine.loadConfig(at: configPath) else {
            configRuleListsProblem = nil
            return
        }
        configRuleListsProblem = ConfigRuleListsProblem(config)
        ignoredConfigProblem = ConfigTreeDiscovery.problemBeyondRepair(
            at: configPath,
            failedFetch: remoteConfigFetches.failure(in: workspace.path),
            mutualReferences: mutualReferences
        )
        guard configRuleListsProblem != .onlyRulesConflict else { return }
        let detector = CustomRuleConflictDetector()
        if let problem = ignoredConfigProblem, problem.dropsOnEveryRun {
            guard problem.rootAloneCause != nil else { return }
            configCustomRuleIds = detector.customRuleIdentifiers(in: config)
        } else {
            configCustomRuleIds = detector
                .customRuleIdentifiers(in: ConfigTreeDiscovery.knowingLinkedRules(config, at: configPath))
        }
    }

    /// Create a default SwiftLint configuration file for the current workspace
    /// - Returns: URL of the created config file, or nil if creation failed
    @discardableResult
    func createDefaultConfigFile() throws -> URL? {
        guard let workspace = currentWorkspace else {
            throw WorkspaceError.invalidPath
        }

        let configPath = workspace.path.appendingPathComponent(
            ".swiftlint.yml"
        )

        if FileManager.default.fileExists(atPath: configPath.path) {
            return configPath
        }

        try writeDefaultConfig(to: configPath)
        updateWorkspaceConfigPath(configPath, workspace: workspace)
        configFileMissing = false

        return configPath
    }
}

private extension WorkspaceManager {
    // NOTE: excluded paths use a `**/` glob so they match build/metadata dirs at
    // ANY depth — including nested SPM packages (e.g. Core/.build) — not just the
    // top-level one. A bare `.build` only excludes the workspace-root `.build`.
    // (DefaultExclusions.directories stays bare; a walk through the workspace asks
    // about each folder by its name, at any depth.)
    static let defaultConfigTemplate = """
    # SwiftLint Configuration
    # This configuration follows best practices for excluding third-party code
    # and setting reasonable defaults for a Swift project.

    # Exclude build artifacts and dependencies at any depth.
    # (** matches nested packages, e.g. Core/.build; globs must be quoted in YAML.)
    excluded:
      - "**/.build"               # Swift Package Manager build output
      - "**/Pods"                 # CocoaPods dependencies
      - "**/.git"                 # Git metadata
      - "**/DerivedData"          # Xcode build artifacts
      - "**/.swiftpm"             # Swift Package Manager metadata
      - "**/xcuserdata"           # Xcode user-specific data
      - "**/.xcode"               # Xcode project files

    # Disable rules that are too strict for development
    disabled_rules:
      - todo                      # Allow TODO comments during development
      - trailing_whitespace       # Can be handled by Xcode

    # Opt-in rules (enable specific rules that are valuable)
    opt_in_rules:
      - empty_count               # Prefer isEmpty over count == 0
      - empty_string              # Prefer isEmpty over == ""
      - first_where               # Prefer first(where:) over filter.first
      - force_unwrapping          # Warn about force unwraps
      - implicitly_unwrapped_optional  # Warn about IUOs
      - overridden_super_call     # Ensure super calls in overrides
      - prohibited_super_call    # Prevent incorrect super calls
      - redundant_nil_coalescing  # Remove redundant ?? nil
      - single_test_class         # One test class per file
      - unneeded_parentheses_in_closure_argument  # Clean closure syntax
      - vertical_parameter_alignment_on_call  # Align parameters

    # Rule configurations
    line_length:
      warning: 120
      error: 150
      ignores_function_declarations: true
      ignores_comments: true
      ignores_urls: true

    file_length:
      warning: 500
      error: 1000
      ignore_comment_only_lines: true

    function_body_length:
      warning: 50
      error: 100

    function_parameter_count:
      warning: 5
      error: 8

    type_body_length:
      warning: 300
      error: 500

    cyclomatic_complexity:
      warning: 10
      error: 20

    nesting:
      type_level: 2
      function_level: 3

    # Reporter type (xcode, json, csv, checkstyle, junit, html, emoji, sonarqube, markdown)
    reporter: "xcode"

    """

    func writeDefaultConfig(to configPath: URL) throws {
        // Through a link to a missing file, which it makes, as every other save does.
        try SafeFileWriter.write(Self.defaultConfigTemplate, to: configPath, createBackup: false)
    }

    func updateWorkspaceConfigPath(
        _ configPath: URL,
        workspace: Workspace
    ) {
        var updatedWorkspace = workspace
        updatedWorkspace.configPath = configPath
        currentWorkspace = updatedWorkspace
    }
}
