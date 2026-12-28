//
//  URLConfigFetcher.swift
//  SwiftLintRuleStudio
//
//  Service for downloading YAML configuration from URLs
//

import Foundation
import SwiftLintCLISeam

// MARK: - Protocol

public protocol URLConfigFetcherProtocol: Sendable {
    func fetchConfig(from url: URL) async throws -> String
    func validateURL(_ url: URL) -> URLValidationResult
}

// MARK: - Types

public enum URLValidationResult: Sendable, Equatable {
    case valid
    case insecureScheme
    case invalidFormat
    case unsupportedScheme
}

public enum URLConfigFetcherError: LocalizedError, Sendable {
    case invalidURL
    case insecureURL
    case networkError(String)
    case invalidYAML(String)
    case httpError(statusCode: Int)
    case timeout
    case gistRevision

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The URL is not valid."

        case .insecureURL:
            return "Only HTTPS URLs are supported for security."

        case .networkError(let message):
            return "Network error: \(message)"

        case .invalidYAML(let message):
            return "The fetched content is not valid YAML: \(message)"

        case .httpError(let statusCode):
            return "HTTP error \(statusCode)."

        case .timeout:
            return "Request timed out after 30 seconds."

        case .gistRevision:
            return "This link is to one revision of a Gist. To import a file from it, open the link in a browser, "
                + "click Raw beside the file, and use the address of that page."
        }
    }
}

// MARK: - Implementation

public final class URLConfigFetcher: URLConfigFetcherProtocol, Sendable {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 30
            self.session = URLSession(configuration: config)
        }
    }

    public func fetchConfig(from url: URL) async throws -> String {
        let validation = validateURL(url)
        switch validation {
        case .valid:
            break

        case .insecureScheme:
            throw URLConfigFetcherError.insecureURL

        case .invalidFormat, .unsupportedScheme:
            throw URLConfigFetcherError.invalidURL
        }

        // GitHub has the older file only at an address with its name, which the link doesn't hold. Without the name
        // it gives the newest one, and says nothing.
        guard !Self.isGistRevision(url) else {
            throw URLConfigFetcherError.gistRevision
        }

        let resolvedURL = Self.resolveToRawURL(url)

        let (data, response) = try await fetchData(from: resolvedURL)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLConfigFetcherError.networkError("Invalid response.")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw URLConfigFetcherError.httpError(statusCode: httpResponse.statusCode)
        }

        guard let content = String(data: data, encoding: .utf8) else {
            throw URLConfigFetcherError.invalidYAML("Could not decode response as UTF-8 text.")
        }

        // Validate as YAML
        do {
            _ = try ConfigurationYAML.compose(content)
        } catch {
            throw URLConfigFetcherError.invalidYAML(error.localizedDescription)
        }

        return content
    }

    public func validateURL(_ url: URL) -> URLValidationResult {
        guard let scheme = url.scheme?.lowercased() else {
            return .invalidFormat
        }

        if scheme == "http" {
            return .insecureScheme
        }

        if scheme != "https" {
            return .unsupportedScheme
        }

        guard url.host != nil else {
            return .invalidFormat
        }

        return .valid
    }

    // MARK: - URL Resolution

    /// The URL in `text`, as the user typed or pasted it. Spaces and line breaks around it don't count.
    public static func url(from text: String) throws -> URL {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw URLConfigFetcherError.invalidURL
        }
        return url
    }

    /// Converts GitHub blob URLs and Gist URLs to raw content URLs
    public static func resolveToRawURL(_ url: URL) -> URL {
        let host = url.host?.lowercased() ?? ""
        let parts = url.path.split(separator: "/")

        // GitHub blob URL: github.com/owner/repo/blob/branch/path
        // -> raw.githubusercontent.com/owner/repo/branch/path
        // The owner, the repository, the branch and the folders can all be named `blob` too.
        if host == "github.com", parts.count > 3, parts[2] == "blob" {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "raw.githubusercontent.com"
            components.path = "/" + (parts.prefix(2) + parts.dropFirst(3)).joined(separator: "/")
            if let rawURL = components.url {
                return rawURL
            }
        }

        // Gist URL: gist.github.com/user/gistId -> gist.githubusercontent.com/user/gistId/raw
        // Without the user, `raw` goes first. No address without the file's name has a revision's file.
        if host == "gist.github.com", !parts.isEmpty, !parts.prefix(3).contains("raw"), !isGistRevision(url) {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "gist.githubusercontent.com"
            components.path = "/" + (parts.count == 1 ? ["raw"] + parts : parts + ["raw"]).joined(separator: "/")
            if let rawURL = components.url {
                return rawURL
            }
        }

        return url
    }

    /// Whether `url` is the page of one revision of a Gist: `user/gistId/revision`, or the same without the user.
    /// A revision is a commit's full name, which is longer than a Gist's.
    static func isGistRevision(_ url: URL) -> Bool {
        let parts = url.path.split(separator: "/")
        guard url.host?.lowercased() == "gist.github.com", (2...3).contains(parts.count), let last = parts.last else {
            return false
        }
        return last.count == 40 && last.allSatisfy(\.isHexDigit)
    }

    // MARK: - Private

    private func fetchData(from url: URL) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(from: url)
        } catch let error as URLError {
            if error.code == .timedOut {
                throw URLConfigFetcherError.timeout
            }
            throw URLConfigFetcherError.networkError(error.localizedDescription)
        } catch {
            throw URLConfigFetcherError.networkError(error.localizedDescription)
        }
    }
}
