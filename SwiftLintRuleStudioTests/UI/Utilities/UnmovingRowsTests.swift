//
//  UnmovingRowsTests.swift
//  SwiftLintRuleStudioTests
//
//  A List never sees one of these rows change places, whatever its elements do.
//

@testable import SwiftLintRuleStudio
import Testing

struct UnmovingRowsTests {

    private struct Element: Identifiable, Equatable {
        let id: String
        var text = ""
    }

    private func elements(_ ids: String) -> [Element] {
        ids.map { Element(id: String($0)) }
    }

    /// The elements whose row is another after `rows` shows `ids`, in their order there.
    private func replaced(showing ids: String, in rows: inout UnmovingRows<Element>) -> String {
        let before = Set(rows.rows.map(\.id))
        rows.show(elements(ids))
        #expect(rows.rows.map(\.element.id).joined() == ids)
        return rows.rows.filter { !before.contains($0.id) }.map(\.element.id).joined()
    }

    @Test("only an element that changes places gets another row", arguments: [
        ("abcd", "abcd", ""), ("abcd", "bcda", "a"), ("abcd", "dabc", "d"), ("abcd", "acd", ""),
        ("abcd", "axbcd", "x"), ("abcd", "cxd", "x"), ("abcdef", "bcdefa", "a"), ("", "ab", "ab"), ("ab", "", ""),
    ])
    func replacesOnlyMoved(before: String, after: String, replacedElements: String) {
        var rows = UnmovingRows<Element>()
        rows.show(elements(before))
        #expect(replaced(showing: after, in: &rows) == replacedElements)
    }

    @Test("a row whose element changes in place is the same row, with the new element")
    func changesInPlace() {
        var rows = UnmovingRows<Element>()
        rows.show(elements("ab"))
        let before = rows.rows.map(\.id)
        rows.show([Element(id: "a", text: "new"), Element(id: "b")])
        #expect(rows.rows.map(\.id) == before)
        #expect(rows.rows.map(\.element.text) == ["new", ""])
    }

    @Test("an element that left has another row when it is back")
    func comesBack() {
        var rows = UnmovingRows<Element>()
        rows.show(elements("abc"))
        #expect(replaced(showing: "bc", in: &rows).isEmpty)
        #expect(replaced(showing: "bca", in: &rows) == "a")
    }

    @Test("between any two lists, however many come between, the rows in both are in the same order")
    func neverMoves() {
        var generator = SeededGenerator(state: 232)
        var rows = UnmovingRows<Element>()
        var drawn: [[UnmovingRow<Element>.Identity]] = []
        for _ in 0..<300 {
            let ids = "abcdefghij".shuffled(using: &generator).prefix(Int.random(in: 0...10, using: &generator))
            rows.show(elements(String(ids)))
            let latest = rows.rows.map(\.id)
            for earlier in drawn.suffix(8) {
                #expect(earlier.filter(latest.contains) == latest.filter(earlier.contains))
            }
            drawn.append(latest)
        }
    }

    /// SplitMix64, so that a failure happens again.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }
}
