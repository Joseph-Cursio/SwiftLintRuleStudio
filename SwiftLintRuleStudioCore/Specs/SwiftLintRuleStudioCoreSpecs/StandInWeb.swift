import Foundation
import os

/// Takes the web's place for one fetch, so that no scenario needs the network. It answers with the files a scenario
/// gives, and keeps the addresses it was asked for.
nonisolated final class StandInWeb: Sendable {
    /// What a server does when it is asked for an address.
    enum Answer: Sendable {
        case file(Data)
        case timeout
    }

    private static let header = "X-Scenario"
    /// The webs in use, by the name their session sends along, since `URLSession` makes each ``Visit`` itself.
    private static let webs = OSAllocatedUnfairLock<[String: StandInWeb]>(initialState: [:])

    private let answers: [String: Answer]
    /// The answer for every other address, or nil for "not found".
    private let otherwise: Answer?
    private let asked = OSAllocatedUnfairLock<[String]>(initialState: [])

    init(_ answers: [String: Answer], otherwise: Answer? = nil) {
        self.answers = answers
        self.otherwise = otherwise
    }

    /// The addresses asked for so far, in order.
    var addressesAsked: [String] {
        asked.withLock { $0 }
    }

    /// Gives `body` a session that reaches this web and nothing else.
    @MainActor
    func withSession<Result>(_ body: (URLSession) async throws -> Result) async rethrows -> Result {
        let name = UUID().uuidString
        Self.webs.withLock { $0[name] = self }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Visit.self]
        configuration.httpAdditionalHeaders = [Self.header: name]
        let session = URLSession(configuration: configuration)
        defer {
            session.invalidateAndCancel()
            Self.webs.withLock { $0[name] = nil }
        }
        return try await body(session)
    }

    private func answer(for address: String) -> Answer? {
        asked.withLock { $0.append(address) }
        return answers[address] ?? otherwise
    }

    /// One request of such a session.
    private final class Visit: URLProtocol {
        override static func canInit(with _: URLRequest) -> Bool { true }

        override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let url = request.url,
                  let name = request.value(forHTTPHeaderField: StandInWeb.header),
                  let web = StandInWeb.webs.withLock({ $0[name] }) else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
                return
            }
            switch web.answer(for: url.absoluteString) {
            case let .file(data): finish(status: 200, data: data, at: url)
            case .timeout: client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            case nil: finish(status: 404, data: Data(), at: url)
            }
        }

        override func stopLoading() {
            // The whole answer has been given by then.
        }

        private func finish(status: Int, data: Data, at url: URL) {
            guard let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: nil, headerFields: nil
            ) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}
