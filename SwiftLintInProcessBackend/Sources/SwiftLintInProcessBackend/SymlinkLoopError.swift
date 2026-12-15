import Foundation

/// The workspace has a folder symlink SwiftLint would follow round for ever.
struct SymlinkLoopError: LocalizedError, Equatable {
    /// An entry that, added to `excluded`, keeps SwiftLint from following a link on the loop.
    enum Exclusion: Equatable {
        /// The link itself.
        case link(String)
        /// The folder that holds the link, where naming the link doesn't skip it. In a workspace
        /// spelled under `/private`, as an open panel gives one in `/tmp` or `/var`, SwiftLint
        /// spells the patterns with that prefix and matches the link's path without it.
        case folder(String, holding: String)
    }

    /// The link that leads back into a folder holding it or, when the loop has none, each link
    /// on it. Relative to the workspace when inside it.
    let links: [String]
    /// What to exclude, when ``SymlinkLoopCheck`` found an exclusion that works.
    let exclusion: Exclusion?

    var errorDescription: String? {
        route + ", round and round until it crashes, so the lint stopped before it started. " + advice
    }

    private var route: String {
        if links.count == 1 {
            return "SwiftLint follows the symlink at \(links[0]) back into a folder that holds it"
        }
        return "SwiftLint follows the symlinks at \(links.formatted(.list(type: .and).locale(Self.locale))) "
            + "from one to the next and back"
    }

    private var advice: String {
        let removal = links.count == 1 ? "remove the link" : "remove one of the links"
        switch exclusion {
        case .link(let link):
            return "Add \(links.count == 1 ? "it" : link) to `excluded` and SwiftLint skips it."

        case let .folder(folder, link):
            return "In a workspace under /tmp or /var, SwiftLint doesn't skip a symlink `excluded` names: "
                + "exclude \(folder), the folder that holds \(links.count == 1 ? "it" : link), or \(removal)."

        case nil:
            return "To lint this workspace, \(removal): excluding \(links.count == 1 ? "it" : "one") isn't enough here."
        }
    }

    /// The rest of the message is English whatever the user's locale.
    private static let locale = Locale(identifier: "en_US")
}
