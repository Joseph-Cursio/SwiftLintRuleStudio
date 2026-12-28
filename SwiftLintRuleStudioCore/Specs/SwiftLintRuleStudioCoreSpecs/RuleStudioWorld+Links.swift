import Foundation
import Gherkin
import SwiftLintRuleStudioCore

/// Import Config: what it fetches for the link the user types.
extension RuleStudioWorld {
    /// What Import Config shows after the user clicks **Fetch**.
    enum Fetched {
        case configuration(String)
        case error(String)
    }

    /// `When the user fetches …`.
    func fetch(_ link: String) async {
        fetched = await Self.fetch(link, from: StandInWeb(answers))
    }

    /// The configuration on screen, or the failure of a step that needs one.
    func requireFetchedConfiguration() throws -> String {
        switch try requireFetched() {
        case let .configuration(text): return text
        case let .error(message): throw StepFailure("Import Config shows an error: \(message)")
        }
    }

    /// The error on screen, or the failure of a step that needs one.
    func requireFetchError() throws -> String {
        switch try requireFetched() {
        case .configuration: throw StepFailure("Import Config shows a configuration, and no error.")
        case let .error(message): return message
        }
    }

    /// The address the app asks for the config behind `link`, or its message if it asks for none.
    static func address(for link: String) async throws -> String {
        let web = StandInWeb([:], otherwise: .file(Data("disabled_rules: [todo]\n".utf8)))
        let fetched = await fetch(link, from: web)
        let asked = web.addressesAsked
        if let address = asked.first {
            guard asked.count == 1 else {
                throw StepFailure("The app asked for more than one address: \(asked.joined(separator: ", "))")
            }
            return address
        }
        guard case let .error(message) = fetched else {
            throw StepFailure("The app shows a configuration without having asked for \(link).")
        }
        return message
    }

    /// Reads the text the user typed as the screen's `fetchPreview()` does, then fetches it with the app's own fetcher.
    private static func fetch(_ link: String, from web: StandInWeb) async -> Fetched {
        guard let url = URL(string: link) else {
            return .error(URLConfigFetcherError.invalidURL.localizedDescription)
        }
        do {
            let preview = try await web.withSession { session in
                try await ConfigImportService(fetcher: URLConfigFetcher(session: session))
                    .fetchAndPreview(from: url, currentConfigPath: nil)
            }
            return .configuration(preview.fetchedYAML)
        } catch {
            return .error(error.localizedDescription)
        }
    }

    private func requireFetched() throws -> Fetched {
        guard let fetched else {
            throw StepFailure("Nothing is fetched yet: the scenario needs \"When the user fetches …\".")
        }
        return fetched
    }
}
