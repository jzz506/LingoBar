import CoreKit
import Foundation
import Testing
@testable import LingoBarApp

@Suite("Permission center")
struct PermissionCenterTests {
    @Test("reports unknown, denied and authorized without requesting")
    func statuses() {
        let center = PermissionCenter(probe: FakePermissionProbe(statuses: [
            .accessibility: .denied,
            .screenRecording: .authorized,
            .automation: .unknown
        ]), history: InMemoryPermissionHistory())

        let states = center.states()
        #expect(states.count == 3)
        #expect(states.first { $0.kind == .accessibility }?.status == .denied)
        #expect(states.first { $0.kind == .screenRecording }?.status == .authorized)
        #expect(states.first { $0.kind == .automation }?.status == .unknown)
    }

    @Test("every state carries purpose, guidance and a non-requesting settings link")
    func guidance() {
        let center = PermissionCenter(probe: FakePermissionProbe(statuses: [:]), history: InMemoryPermissionHistory())
        for state in center.states() {
            #expect(!state.purpose.isEmpty)
            #expect(state.guidance.contains("系统设置"))
            if state.kind != .automation {
                #expect(state.settingsURL != nil)
            }
        }
    }

    @Test("not determined is preserved when a probe reports it")
    func notDetermined() {
        let center = PermissionCenter(probe: FakePermissionProbe(statuses: [.screenRecording: .notDetermined]), history: InMemoryPermissionHistory())
        #expect(center.state(for: .screenRecording).status == .notDetermined)
    }

    @Test("refresh observes a changed system status without prompting")
    func refreshObservesChange() {
        let probe = MutablePermissionProbe([.accessibility: .notDetermined])
        let center = PermissionCenter(probe: probe, history: InMemoryPermissionHistory())
        #expect(center.state(for: .accessibility).status == .notDetermined)
        probe.set(.accessibility, .authorized)
        #expect(center.state(for: .accessibility).status == .authorized)
        probe.set(.accessibility, .notDetermined)
        #expect(center.state(for: .accessibility).status == .denied)
        #expect(center.state(for: .accessibility).statusDetail == L10n.permissionStatusRevokedDetail)
    }

    @Test("opening System Settings turns not determined into denied")
    func attemptedSettings() {
        let history = InMemoryPermissionHistory()
        let center = PermissionCenter(
            probe: FakePermissionProbe(statuses: [.accessibility: .notDetermined]),
            history: history
        )
        #expect(center.state(for: .accessibility).status == .notDetermined)
        center.markUserOpenedSettings(for: .accessibility)
        #expect(center.state(for: .accessibility).status == .denied)
        #expect(center.state(for: .accessibility).statusDetail == L10n.permissionStatusDeniedDetail)
    }

    @Test("authorization history survives a restart")
    func historySurvivesRestart() throws {
        let suite = "LingoBarTests.PermissionHistory.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = UserDefaultsPermissionHistory(defaults: defaults)

        let first = PermissionCenter(
            probe: FakePermissionProbe(statuses: [.accessibility: .authorized]),
            history: history
        )
        #expect(first.state(for: .accessibility).status == .authorized)

        let afterRestart = PermissionCenter(
            probe: FakePermissionProbe(statuses: [.accessibility: .notDetermined]),
            history: UserDefaultsPermissionHistory(defaults: defaults)
        )
        #expect(afterRestart.state(for: .accessibility).status == .denied)
        #expect(afterRestart.state(for: .accessibility).statusDetail == L10n.permissionStatusRevokedDetail)
    }

    @Test("settings model republishes refreshed states")
    @MainActor
    func settingsModelRefresh() throws {
        let suite = "LingoBarTests.PermissionModel.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let probe = MutablePermissionProbe([.accessibility: .notDetermined])
        let model = SettingsModel(
            store: UserDefaultsSettingsStore(defaults: defaults),
            permissions: PermissionCenter(probe: probe, history: InMemoryPermissionHistory()),
            logs: LogBuffer()
        )
        #expect(model.permissionStates.first { $0.kind == .accessibility }?.status == .notDetermined)
        probe.set(.accessibility, .authorized)
        model.refreshPermissions()
        #expect(model.permissionStates.first { $0.kind == .accessibility }?.status == .authorized)
    }
}