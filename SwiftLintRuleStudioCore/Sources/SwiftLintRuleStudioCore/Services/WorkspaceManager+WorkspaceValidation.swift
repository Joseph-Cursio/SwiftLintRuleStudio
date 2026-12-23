//
//  WorkspaceManager+WorkspaceValidation.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation

public extension WorkspaceManager {
    /// Validate that a directory is a valid Swift project workspace
    func validateSwiftWorkspace(at url: URL) throws {
        let indicators = try scanTopLevelIndicators(at: url)
        if indicators.hasProjectMarker {
            return
        }

        let hasSwiftFiles = indicators.hasSwiftFiles
            || hasSwiftFilesWithinDepth(
                at: url,
                maxDepth: 3
            )
        if !hasSwiftFiles {
            throw WorkspaceError.notASwiftProject(
                directory: url.lastPathComponent
            )
        }
    }
}

private extension WorkspaceManager {
    struct WorkspaceIndicators {
        let hasProjectMarker: Bool
        let hasSwiftFiles: Bool
    }

    func scanTopLevelIndicators(
        at url: URL
    ) throws -> WorkspaceIndicators {
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [
                    .isDirectoryKey, .isRegularFileKey
                ]
            )
            var hasSwiftFiles = false
            var hasProjectMarker = false

            for item in contents {
                if isProjectMarker(item) {
                    hasProjectMarker = true
                }
                if item.pathExtension.lowercased() == "swift" {
                    hasSwiftFiles = true
                }
            }

            return WorkspaceIndicators(
                hasProjectMarker: hasProjectMarker,
                hasSwiftFiles: hasSwiftFiles
            )
        } catch {
            throw WorkspaceError.accessDenied
        }
    }

    func hasSwiftFilesWithinDepth(
        at url: URL,
        maxDepth: Int
    ) -> Bool {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return false
        }

        for case let fileURL as URL in enumerator {
            // The enumerator's own level, not one counted from the path: under /tmp and /var the paths it
            // gives start with /private, which `url` doesn't.
            if enumerator.level > maxDepth || DefaultExclusions.excludes(fileURL) {
                enumerator.skipDescendants()
                continue
            }

            if fileURL.pathExtension.lowercased() == "swift" {
                return true
            }
        }

        return false
    }
}

// Internal rather than private so a test can call it directly; the rest of the scan stays private.
extension WorkspaceManager {
    func isProjectMarker(_ url: URL) -> Bool {
        let itemName = url.lastPathComponent
        if itemName.hasSuffix(".xcodeproj")
            || itemName.hasSuffix(".xcworkspace") {
            return true
        }
        return itemName == "Package.swift" || itemName == ".swiftpm"
    }
}
