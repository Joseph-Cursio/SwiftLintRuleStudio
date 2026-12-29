import Foundation
import Testing

/// Specs/OUTCOMES.md groups the features by what they let a user do, so it goes stale when one is added or renamed.
struct OutcomesPageTests {
    @Test
    func outcomesPageListsEveryFeature() throws {
        let specs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: specs.appendingPathComponent("OUTCOMES.md"), encoding: .utf8)
        let targets = page.components(separatedBy: "](").dropFirst().map { $0.prefix { !")#".contains($0) } }
        let links = Set(targets.map(String.init).filter { $0.hasPrefix("Features/") })
        let files = try FileManager.default.subpathsOfDirectory(atPath: specs.path)
            .filter { $0.hasPrefix("Features/") && $0.hasSuffix(".feature") }
        #expect(!files.isEmpty, "No features found in \(specs.path)")

        for file in files {
            #expect(links.contains(file), "Specs/OUTCOMES.md doesn't list \(file)")
        }
        for link in links {
            #expect(files.contains(link), "Specs/OUTCOMES.md links to \(link), which isn't there")
        }
    }
}
