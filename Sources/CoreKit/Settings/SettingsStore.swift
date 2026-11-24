import Foundation

public enum SettingsStoreError: Error, Equatable, Sendable {
    case encodingFailed
}

/// Minimal persistence boundary for `AppSettings`.
///
/// The store is deliberately separate from the SQLite history database: settings
/// contain no user content and writing them must not create a history database.
public protocol SettingsStoring: Sendable {
    func load() -> AppSettings
    func save(_ settings: AppSettings) throws
}

/// JSON-in-UserDefaults store. This is the single settings persistence path for
/// the app; it does not introduce a second configuration system or a new schema.
public final class UserDefaultsSettingsStore: SettingsStoring, @unchecked Sendable {
    public static let defaultKey = "LingoBar.AppSettings.v1"

    private let defaults: UserDefaults
    private let key: String
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard, key: String = defaultKey) {
        self.defaults = defaults
        self.key = key
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    public func load() -> AppSettings {
        lock.lock()
        defer { lock.unlock() }
        guard let data = defaults.data(forKey: key),
              let settings = try? decoder.decode(AppSettings.self, from: data) else {
            return .defaults
        }
        return settings
    }

    public func save(_ settings: AppSettings) throws {
        lock.lock()
        defer { lock.unlock() }
        do {
            let data = try encoder.encode(settings)
            defaults.set(data, forKey: key)
        } catch {
            throw SettingsStoreError.encodingFailed
        }
    }
}

/// Test double; also useful for previews where no defaults suite should be touched.
public final class InMemorySettingsStore: SettingsStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var settings: AppSettings

    public init(settings: AppSettings = .defaults) {
        self.settings = settings
    }

    public func load() -> AppSettings {
        lock.lock()
        defer { lock.unlock() }
        return settings
    }

    public func save(_ settings: AppSettings) throws {
        lock.lock()
        defer { lock.unlock() }
        self.settings = settings
    }
}
