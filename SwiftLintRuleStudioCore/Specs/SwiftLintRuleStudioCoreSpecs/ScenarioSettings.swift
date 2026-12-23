import Foundation

/// The app's settings, kept in memory: a scenario leaves nothing in this Mac's preferences.
nonisolated final class ScenarioSettings: UserDefaults, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    override func object(forKey name: String) -> Any? {
        lock.withLock { values[name] }
    }

    override func data(forKey name: String) -> Data? {
        object(forKey: name) as? Data
    }

    override func dictionary(forKey name: String) -> [String: Any]? {
        object(forKey: name) as? [String: Any]
    }

    override func set(_ value: Any?, forKey name: String) {
        lock.withLock { values[name] = value }
    }
}
