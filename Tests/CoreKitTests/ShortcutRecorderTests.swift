import Foundation
import Testing
import CoreKit

private final class FakeShortcutEventSource: ShortcutEventSource {
    var handler: ((RecorderKeyEvent) -> Bool)?
    var startCount = 0
    var stopCount = 0

    func start(handler: @escaping (RecorderKeyEvent) -> Bool) {
        startCount += 1
        self.handler = handler
    }

    func stop() {
        stopCount += 1
        handler = nil
    }

    @discardableResult
    func send(_ event: RecorderKeyEvent) -> Bool {
        handler?(event) ?? false
    }
}

private func combo(_ keyCode: UInt16, _ modifiers: KeyModifiers) throws -> KeyCombo {
    try KeyCombo(keyCode: keyCode, modifiers: modifiers)
}

@Test func recorderStartsIdleAndEndsAfterAValidCombination() throws {
    let recorder = ShortcutRecorder()
    let optionD = RecorderKeyEvent(keyCode: 0x02, modifiers: [.option])

    #expect(recorder.isRecording == false)
    #expect(recorder.handle(optionD) == nil)

    recorder.beginRecording()
    #expect(recorder.isRecording)

    #expect(recorder.handle(optionD) == .recorded(try combo(0x02, [.option])))
    #expect(recorder.isRecording == false)
    #expect(recorder.handle(optionD) == nil)
}

@Test func recorderRejectsModifierOnlyEventsAndKeepsRecording() throws {
    let recorder = ShortcutRecorder()
    recorder.beginRecording()

    #expect(recorder.handle(RecorderKeyEvent(keyCode: 0x37, modifiers: [.command])) == .rejected(.modifierOnly))
    #expect(recorder.isRecording)

    #expect(recorder.handle(RecorderKeyEvent(keyCode: 0x02, modifiers: [.option])) == .recorded(try combo(0x02, [.option])))
}

@Test func escapeCancelsRecordingEvenWithModifiers() {
    let recorder = ShortcutRecorder()
    recorder.beginRecording()

    #expect(recorder.handle(RecorderKeyEvent(keyCode: KeyCode.escape, modifiers: [])) == .cancelled)
    #expect(recorder.isRecording == false)
    #expect(recorder.handle(RecorderKeyEvent(keyCode: 0x02, modifiers: [.option])) == nil)
}

@Test func recorderRejectsMissingModifierAndUnsupportedFlags() {
    let recorder = ShortcutRecorder()
    recorder.beginRecording()

    #expect(recorder.handle(RecorderKeyEvent(keyCode: 0x02, modifiers: [])) == .rejected(.missingModifier))
    #expect(recorder.isRecording)

    #expect(recorder.handle(RecorderKeyEvent(
        keyCode: 0x02,
        modifiers: [.option],
        hasUnsupportedModifiers: true
    )) == .rejected(.unsupportedModifier))
    #expect(recorder.isRecording)

    #expect(recorder.handle(RecorderKeyEvent(
        keyCode: 0x02,
        modifiers: KeyModifiers(rawValue: 1 << 7)
    )) == .rejected(.unsupportedModifier))
    #expect(recorder.isRecording)
}

@Test func recorderRejectsUnsupportedKey() {
    let recorder = ShortcutRecorder()
    recorder.beginRecording()

    #expect(recorder.handle(RecorderKeyEvent(keyCode: 0xFFFF, modifiers: [.option])) == .rejected(.unsupportedKey))
    #expect(recorder.isRecording)
}

@Test func returnAndEnterAreRecordedOnlyWithAModifier() throws {
    let recorder = ShortcutRecorder()
    recorder.beginRecording()

    #expect(recorder.handle(RecorderKeyEvent(keyCode: KeyCode.returnKey, modifiers: [])) == .rejected(.missingModifier))
    #expect(recorder.isRecording)

    #expect(recorder.handle(RecorderKeyEvent(keyCode: KeyCode.returnKey, modifiers: [.command]))
        == .recorded(try combo(KeyCode.returnKey, [.command])))
}

@Test func endAndCancelBothStopRecording() {
    let recorder = ShortcutRecorder()

    recorder.beginRecording()
    recorder.endRecording()
    #expect(recorder.isRecording == false)

    recorder.beginRecording()
    recorder.cancel()
    #expect(recorder.isRecording == false)
}

@Test func controllerStartsAndStopsAnInjectedSourceOnSuccess() throws {
    let recorder = ShortcutRecorder()
    let source = FakeShortcutEventSource()
    let controller = ShortcutRecordingController(recorder: recorder)

    #expect(controller.beginRecording(using: source))
    #expect(source.startCount == 1)
    #expect(recorder.isRecording)

    #expect(source.send(RecorderKeyEvent(keyCode: 0x01, modifiers: [.option, .shift])))
    #expect(recorder.isRecording == false)
    #expect(source.stopCount == 1)
}

@Test func controllerKeepsSourceAliveAfterRejectedEventAndStopsOnCancel() {
    let recorder = ShortcutRecorder()
    let source = FakeShortcutEventSource()
    let controller = ShortcutRecordingController(recorder: recorder)

    #expect(controller.beginRecording(using: source))
    #expect(source.send(RecorderKeyEvent(keyCode: 0x02, modifiers: [])))
    #expect(source.stopCount == 0)
    #expect(recorder.isRecording)

    controller.cancel()
    #expect(source.stopCount == 1)
    #expect(recorder.isRecording == false)
}

@Test func controllerRefusesASecondConcurrentRecording() {
    let recorder = ShortcutRecorder()
    let first = FakeShortcutEventSource()
    let second = FakeShortcutEventSource()
    let controller = ShortcutRecordingController(recorder: recorder)

    #expect(controller.beginRecording(using: first))
    #expect(controller.beginRecording(using: second) == false)
    #expect(first.startCount == 1)
    #expect(second.startCount == 0)

    controller.endRecording()
    #expect(first.stopCount == 1)
}

@Test func appKitEventSourceTypeIsCompiledWithoutStartingAMonitor() {
    let type: AppKitShortcutEventSource.Type = AppKitShortcutEventSource.self
    #expect(String(describing: type).contains("AppKitShortcutEventSource"))
}