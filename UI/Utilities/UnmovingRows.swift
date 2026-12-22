//
//  UnmovingRows.swift
//  SwiftLintRuleStudio
//
//  Rows for a List that never move, only leave it and come back.
//

/// A row of ``UnmovingRows``.
nonisolated struct UnmovingRow<Element: Identifiable>: Identifiable {
    struct Identity: Hashable {
        let element: Element.ID
        let version: Int
    }

    let id: Identity
    let element: Element
}

/// The rows of a `List` whose elements may change places.
///
/// Moving a row crashes AppKit once something has read the list through accessibility, as VoiceOver and
/// UI tests do: updating the table, it measures a row it can't find any more (macOS 27.3, issue #232).
/// Adding and removing rows doesn't. So an element that changes places gets a row with another identity, and
/// SwiftUI takes the old row out and puts a new one in. One that leaves gets another too, for when it is
/// back: SwiftUI may draw only the last of several changes, and to it an element that left and came back
/// elsewhere has moved.
///
/// Give each row its element's id as its `tag`, so that the selection stays with the element.
nonisolated struct UnmovingRows<Element: Identifiable> {
    typealias Row = UnmovingRow<Element>

    private(set) var rows: [Row] = []
    /// How often each element has changed places or left.
    private var versions: [Element.ID: Int] = [:]

    /// Shows `elements`, whose ids are unique, in their order.
    mutating func show(_ elements: [Element]) {
        let old = rows.map(\.element.id)
        let new = elements.map(\.id)
        for identifier in Self.moved(from: old, to: new) + Set(old).subtracting(new) {
            versions[identifier, default: 0] += 1
        }
        rows = elements.map { Row(id: Row.Identity(element: $0.id, version: versions[$0.id, default: 0]), element: $0) }
    }

    /// As few as can be of the ids in both orders, such that the others come in the same order in each.
    private static func moved(from old: [Element.ID], to new: [Element.ID]) -> [Element.ID] {
        let staying = Set(old).intersection(new)
        let before = old.filter(staying.contains)
        let after = new.filter(staying.contains)
        guard before != after else { return [] }
        return after.difference(from: before).insertions.map { change in
            switch change {
            case .insert(_, let identifier, _), .remove(_, let identifier, _): identifier
            }
        }
    }
}
