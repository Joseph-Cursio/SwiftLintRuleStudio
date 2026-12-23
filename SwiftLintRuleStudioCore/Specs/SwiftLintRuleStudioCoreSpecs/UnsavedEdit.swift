import SwiftLintRuleStudioCore

/// A change to the .swiftlint.yml that a screen of the app shows and hasn't saved. The screens are in the app, which
/// the specs can't reach, so this takes the place of their models.
final class UnsavedEdit: UnsavedChangeHolder {
    private(set) var unsavedChange: String?
    private let write: () throws -> Void

    /// `name` is what the app calls the change when it asks about it.
    init(named name: String, write: @escaping () throws -> Void) {
        unsavedChange = name
        self.write = write
    }

    func saveUnsavedChange() throws {
        try write()
        unsavedChange = nil
    }

    func discardUnsavedChange() {
        unsavedChange = nil
    }
}
