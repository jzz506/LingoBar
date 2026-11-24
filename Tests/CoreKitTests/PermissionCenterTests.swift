import CoreKit
import Testing

@Suite("Permission center")
struct PermissionCenterTests {
    @Test("reports unknown, denied and authorized without requesting")
    func statuses() {
        let center = PermissionCenter(probe: FakePermissionProbe(statuses: [
            .accessibility: .denied,
            .screenRecording: .authorized,
            .automation: .unknown
        ]))

        let states = center.states()
        #expect(states.count == 3)
        #expect(states.first { $0.kind == .accessibility }?.status == .denied)
        #expect(states.first { $0.kind == .screenRecording }?.status == .authorized)
        #expect(states.first { $0.kind == .automation }?.status == .unknown)
    }

    @Test("every state carries purpose, guidance and a non-requesting settings link")
    func guidance() {
        let center = PermissionCenter(probe: FakePermissionProbe(statuses: [:]))
        for state in center.states() {
            #expect(!state.purpose.isEmpty)
            #expect(state.guidance.contains("System Settings"))
            if state.kind != .automation {
                #expect(state.settingsURL != nil)
            }
        }
    }

    @Test("not determined is preserved when a probe reports it")
    func notDetermined() {
        let center = PermissionCenter(probe: FakePermissionProbe(statuses: [.screenRecording: .notDetermined]))
        #expect(center.state(for: .screenRecording).status == .notDetermined)
    }
}