//
//  LineAlignment.swift
//  SwiftLintRuleStudio
//
//  Finds where equal lines of code of a file went in an edit
//

/// Which of the equal lines of a file is which after an edit, from their line numbers alone.
///
/// Like a diff, it takes the lines before the edit to have stayed, and the ones after it to have all moved by the same
/// number of lines. What is left, between the two, it leaves for the caller to judge.
nonisolated struct LineAlignment {
    struct Pair: Equatable {
        let old: Int
        let new: Int
    }

    private(set) var pairs: [Pair] = []
    private(set) var restOfOld: [Int] = []
    private(set) var restOfNew: [Int] = []

    /// `old` and `new` are line numbers in ascending order, each once.
    init(old: [Int], new: [Int]) {
        if let shift = Self.onlyShift(from: old, to: new) {
            let (oldLines, newLines) = (Set(old), Set(new))
            pairs = old.filter { newLines.contains($0 + shift) }.map { Pair(old: $0, new: $0 + shift) }
            restOfOld = old.filter { !newLines.contains($0 + shift) }
            restOfNew = new.filter { !oldLines.contains($0 - shift) }
            return
        }

        let count = min(old.count, new.count)
        let before = zip(old, new).prefix { $0 == $1 }.count
        var after = 0
        if let lastOld = old.last, let lastNew = new.last {
            let shift = lastNew - lastOld
            after = zip(old.reversed(), new.reversed()).prefix { $1 - $0 == shift }.count
            // The last line alone has moved by some number whichever line it is, unless it hasn't moved.
            if after == 1, shift != 0 { after = 0 }
        }
        after = min(after, count - before)
        pairs = zip(old.prefix(before), new).map(Pair.init)
            + zip(old.suffix(after), new.suffix(after)).map(Pair.init)
        restOfOld = Array(old.dropFirst(before).dropLast(after))
        restOfNew = Array(new.dropFirst(before).dropLast(after))
    }

    /// The number of lines that all of `old` moved by, or if there are fewer of them, that all of `new` did. Zero if
    /// that fits, and nil if no number does, or if several do.
    private static func onlyShift(from old: [Int], to new: [Int]) -> Int? {
        let isOldFewer = old.count <= new.count
        let (fewer, more) = isOldFewer ? (old, new) : (new, old)
        guard let first = fewer.first, let last = fewer.last else { return nil }
        let targets = Set(more)
        func fits(_ shift: Int) -> Bool {
            targets.contains(last + shift) && fewer.allSatisfy { targets.contains($0 + shift) }
        }
        if fits(0) { return 0 }
        // The first of the fewer lines leaves enough after it for the others.
        let fitting = more.prefix(more.count - fewer.count + 1).lazy.map { $0 - first }.filter(fits).prefix(2)
        let shifts = Array(fitting)
        guard shifts.count == 1 else { return nil }
        return isOldFewer ? shifts[0] : -shifts[0]
    }
}
