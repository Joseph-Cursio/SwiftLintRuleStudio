//
//  URLConfigFetcherResolveURLTests.swift
//  SwiftLintRuleStudioTests
//
//  Tests for URLConfigFetcher.resolveToRawURL (GitHub blob / Gist → raw
//  rewriting). Split from URLConfigFetcherTests.swift to keep that file
//  under the file_length limit.
//

import Foundation
@testable import SwiftLintRuleStudioCore
import Testing

// MARK: - resolveToRawURL

@Suite("URLConfigFetcher.resolveToRawURL")
struct URLConfigFetcherResolveURLTests {

    @Test("rewrites github.com /blob/ URLs to raw.githubusercontent.com")
    func rewritesGithubBlobURL() throws {
        let blob = try #require(URL(string: "https://github.com/realm/SwiftLint/blob/main/.swiftlint.yml"))
        let raw = URLConfigFetcher.resolveToRawURL(blob)
        #expect(raw.host == "raw.githubusercontent.com")
        #expect(raw.path == "/realm/SwiftLint/main/.swiftlint.yml")
        #expect(raw.scheme == "https")
    }

    @Test("takes out only the blob GitHub puts after the repository's name (#366)", arguments: [
        ("/acme/app/blob/main/config/blob/.swiftlint.yml", "/acme/app/main/config/blob/.swiftlint.yml"),
        ("/acme/app/blob/blob/lint.yml", "/acme/app/blob/lint.yml"),
        ("/acme/blob/blob/main/lint.yml", "/acme/blob/main/lint.yml"),
        ("/blob/app/blob/main/lint.yml", "/blob/app/main/lint.yml"),
    ])
    func takesOutOneBlob(path: String, rawPath: String) throws {
        let page = try #require(URL(string: "https://github.com" + path))
        #expect(URLConfigFetcher.resolveToRawURL(page).absoluteString == "https://raw.githubusercontent.com" + rawPath)
    }

    @Test("leaves a GitHub URL alone when blob is only a name in it (#366)", arguments: [
        "https://github.com/acme/blob/raw/main/lint.yml",
        "https://github.com/acme/app/raw/main/blob/lint.yml",
    ])
    func leavesNamesAlone(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(URLConfigFetcher.resolveToRawURL(url) == url)
    }

    @Test("rewrites gist.github.com URLs to gist.githubusercontent.com/.../raw")
    func rewritesGistURL() throws {
        let gist = try #require(URL(string: "https://gist.github.com/alice/abc123"))
        let raw = URLConfigFetcher.resolveToRawURL(gist)
        #expect(raw.host == "gist.githubusercontent.com")
        #expect(raw.path == "/alice/abc123/raw")
    }

    nonisolated private static let revision = "4b2258a342634340d50b8d73864818e1175cfe03"

    @Test("puts raw where GitHub has the file, whatever the gist URL names (#369)", arguments: [
        ("/abc123", "/raw/abc123"),
        ("/rawan/abc123", "/rawan/abc123/raw"),
        ("/alice/abc123/", "/alice/abc123/raw"),
    ])
    func putsRawInPlace(path: String, rawPath: String) throws {
        let page = try #require(URL(string: "https://gist.github.com" + path))
        #expect(URLConfigFetcher.resolveToRawURL(page).absoluteString == "https://gist.githubusercontent.com" + rawPath)
    }

    /// Any address made from such a link has the newest file, not the revision's.
    @Test("refuses a link to one revision of a gist (#369)", arguments: [
        "https://gist.github.com/alice/abc123/\(revision)",
        "https://gist.github.com/abc123/\(revision)",
        "https://gist.github.com/alice/abc123/\(revision)/#file-lint-yml",
    ])
    func refusesRevision(link: String) async throws {
        let page = try #require(URL(string: link))
        #expect(URLConfigFetcher.resolveToRawURL(page) == page)
        let error = await #expect(throws: URLConfigFetcherError.self) {
            try await URLConfigFetcher().fetchConfig(from: page)
        }
        guard case .gistRevision = error else {
            Issue.record("expected .gistRevision, got \(String(describing: error))")
            return
        }
    }

    @Test("a link to a revision's raw file is no such link", arguments: [
        "https://gist.github.com/alice/abc123/raw/\(revision)/lint.yml",
        "https://gist.github.com/alice/abc123",
        "https://example.com/alice/abc123/\(revision)",
    ])
    func acceptsOthers(link: String) throws {
        #expect(!URLConfigFetcher.isGistRevision(try #require(URL(string: link))))
    }

    @Test("leaves already-raw gist URLs untouched", arguments: [
        "https://gist.github.com/alice/abc123/raw",
        "https://gist.github.com/alice/abc123/raw/\(revision)/lint.yml",
        "https://gist.github.com/raw/abc123",
    ])
    func leavesRawGistAlone(link: String) throws {
        let alreadyRaw = try #require(URL(string: link))
        let resolved = URLConfigFetcher.resolveToRawURL(alreadyRaw)
        #expect(resolved == alreadyRaw)
    }

    @Test("leaves unrelated https URLs untouched")
    func leavesOtherHostsAlone() throws {
        let url = try #require(URL(string: "https://example.com/path/.swiftlint.yml"))
        #expect(URLConfigFetcher.resolveToRawURL(url) == url)
    }

    /// Idempotence: resolving an already-resolved URL must be a no-op, so
    /// `resolveToRawURL(resolveToRawURL(x)) == resolveToRawURL(x)` for every
    /// input class. Each rewrite changes the host away from `github.com` /
    /// `gist.github.com`, so a second pass falls through unchanged — a
    /// regression here (e.g. double-rewriting or re-appending `/raw`) would
    /// corrupt URLs that flow through the resolver more than once.
    /// Surfaced as an idempotence candidate by SwiftInferProperties.
    @Test(
        "resolveToRawURL is idempotent across all input classes",
        arguments: [
            "https://github.com/realm/SwiftLint/blob/main/.swiftlint.yml",            // github blob
            "https://gist.github.com/alice/abc123",                                   // gist (gets /raw)
            "https://gist.github.com/alice/abc123/raw",                               // already-raw gist
            "https://gist.github.com/abc123",                                         // gist without its user
            "https://github.com/realm/SwiftLint",                                     // github, no /blob/
            "https://raw.githubusercontent.com/realm/SwiftLint/main/.swiftlint.yml",  // already raw
            "https://example.com/path/.swiftlint.yml",                                 // unrelated host
        ]
    )
    func resolveToRawURLIsIdempotent(input: String) throws {
        let url = try #require(URL(string: input))
        let once = URLConfigFetcher.resolveToRawURL(url)
        let twice = URLConfigFetcher.resolveToRawURL(once)
        #expect(twice == once)
    }
}
