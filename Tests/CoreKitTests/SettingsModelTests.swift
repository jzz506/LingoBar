import AppKit
import CoreKit
import Foundation
import Testing
@testable import LingoBarApp

@Suite("Settings model")
@MainActor
struct SettingsModelTests {
    private func makeModel(
        defaults: UserDefaults,
        logs: LogBuffer = LogBuffer()
    ) -> SettingsModel {
        SettingsModel(
            store: UserDefaultsSettingsStore(defaults: defaults),
            permissions: PermissionCenter(probe: FakePermissionProbe(statuses: [
                .accessibility: .denied,
                .screenRecording: .authorized,
                .automation: .unknown
            ])),
            logs: logs
        )
    }

    @Test("updates save immediately and reload in a new model")
    func updatesPersist() throws {
        let suiteName = "LingoBarTests.Model.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let model = makeModel(defaults: defaults)
        model.update(\.ocrAutoCopyEnabled, false)
        model.update(\.clipboardFallbackEnabled, true)

        let reloaded = makeModel(defaults: defaults)
        #expect(reloaded.settings.ocrAutoCopyEnabled == false)
        #expect(reloaded.settings.clipboardFallbackEnabled == true)
    }

    @Test("restore defaults persists the default settings")
    func restoreDefaults() throws {
        let suiteName = "LingoBarTests.Model.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let model = makeModel(defaults: defaults)
        model.update(\.historyEnabled, true)
        model.restoreDefaults()
        #expect(model.settings == .defaults)
        #expect(makeModel(defaults: defaults).settings == .defaults)
    }

    @Test("permissions refresh from the injected probe")
    func permissions() throws {
        let suiteName = "LingoBarTests.Model.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel(defaults: defaults)
        #expect(model.permissionStates.count == 3)
        model.refreshPermissions()
        #expect(model.permissionStates.first { $0.kind == .accessibility }?.status == .denied)
    }

    @Test("log export receives only filtered, redacted entries")
    func logExport() throws {
        let defaults = try #require(UserDefaults(suiteName: "LingoBarTests.Model.\(UUID().uuidString)"))
        let logs = LogBuffer()
        let model = makeModel(defaults: defaults, logs: logs)
        logs.append(level: .error, category: "provider", message: "Authorization: Bearer secret")
        model.refreshLogs()

        var exported: [LogEntry] = []
        model.onExportLogs = { exported = $0 }
        model.requestLogExport()

        #expect(exported.count == 1)
        #expect(exported.first?.message.contains("secret") == false)
    }
}