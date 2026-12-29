//
//  SharedConfigNotice.swift
//  SwiftLintRuleStudio
//
//  Says that a save changes a file outside the project's own .swiftlint.yml, when that is a symlink.
//

import SwiftLintRuleStudioCore
import SwiftUI

/// Shown beside whatever saves the configuration at `configPath`. Empty unless that is a link.
struct SharedConfigNotice: View {
    let configPath: URL?

    var body: some View {
        if let text = Self.text(for: configPath) {
            Label(text, systemImage: "link")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("SharedConfigNotice")
        }
    }

    /// The notice for the configuration at `configPath`, or nil when that isn't a link.
    static func text(for configPath: URL?) -> String? {
        guard let configPath, let file = ConfigurationLink.destination(of: configPath) else { return nil }
        let link = "\(configPath.lastPathComponent) is a link to \(file.path)"
        return FileManager.default.fileExists(atPath: file.path)
            ? link + ". Your change goes to that file, and so to every project that uses it."
            : link + ", which isn't there. Your change creates that file."
    }
}

#Preview {
    // Empty: nothing is at this path.
    SharedConfigNotice(configPath: URL(fileURLWithPath: "/nowhere/.swiftlint.yml"))
        .padding()
}
