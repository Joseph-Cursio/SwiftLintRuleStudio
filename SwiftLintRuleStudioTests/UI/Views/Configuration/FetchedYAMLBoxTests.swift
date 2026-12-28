//
//  FetchedYAMLBoxTests.swift
//  SwiftLintRuleStudioTests
//
//  The file Import Config has fetched can be read to its end (#378)
//

import AppKit
@testable import SwiftLintRuleStudio
import SwiftUI
import Testing

@MainActor
struct FetchedYAMLBoxTests {
    /// The height of the box, and of what it scrolls through, on a screen like Import Config's.
    private func heights(lines: Int) async throws -> (box: CGFloat, content: CGFloat) {
        let yaml = (1...lines).map { "  - rule_number_\($0)" }.joined(separator: "\n")
        let screen = ScrollView { FetchedYAMLBox(yaml: yaml) }
        let host = NSHostingView(rootView: screen.frame(width: 600, height: 800))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 800), styleMask: [], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil }

        // The screen's own scroll view, then the box in it. Its content gets its size a moment later.
        for _ in 0..<200 {
            host.layoutSubtreeIfNeeded()
            if let box = scrollViews(in: host).dropFirst().first, let content = box.documentView?.frame.height,
               content > 0 {
                return (box.frame.height, content)
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw NeverLaidOut()
    }

    private struct NeverLaidOut: Error {}

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { subview in
            ((subview as? NSScrollView).map { [$0] } ?? []) + scrollViews(in: subview)
        }
    }

    @Test("a long file is scrolled through to its last line")
    func longFile() async throws {
        let hundred = try await heights(lines: 100)
        let twoHundred = try await heights(lines: 200)
        #expect(hundred.box <= 200)
        #expect(hundred.content > 100 * 10)
        // Every line counts, so none is left out.
        let line = (twoHundred.content - hundred.content) / 100
        #expect(line > 10)
    }

    @Test("a short file has a box no taller than it needs")
    func shortFile() async throws {
        let short = try await heights(lines: 2)
        #expect(short.box < 100)
        #expect(short.content <= short.box)
    }
}
