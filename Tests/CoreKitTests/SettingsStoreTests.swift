import CoreKit
import Foundation
import Testing

@Suite("Settings store")
struct SettingsStoreTests {
    @Test("round-trips AppSettings through an isolated defaults suite")
    func roundTrip() throws {
        let suiteName = "LingoBarTests.Settings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsSettingsStore(defaults: defaults)
        var settings = AppSettings.defaults
        settings.targetLanguage = Locale.Language(identifier: "ja")
        settings.ocrAutoCopyEnabled = false
        settings.clipboardFallbackEnabled = true
        try store.save(settings)

        let loaded = store.load()
        #expect(loaded.targetLanguage == settings.targetLanguage)
        #expect(loaded.ocrAutoCopyEnabled == false)
        #expect(loaded.clipboardFallbackEnabled == true)
    }

    @Test("missing or malformed data falls back to defaults")
    func fallback() throws {
        let suiteName = "LingoBarTests.Settings.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsSettingsStore(defaults: defaults)

        #expect(store.load() == .defaults)
        defaults.set(Data("not json".utf8), forKey: UserDefaultsSettingsStore.defaultKey)
        #expect(store.load() == .defaults)
    }

    @Test("in-memory store is a complete test double")
    func inMemory() throws {
        let store = InMemorySettingsStore()
        var settings = AppSettings.defaults
        settings.historyEnabled = true
        try store.save(settings)
        #expect(store.load().historyEnabled == true)
    }
}