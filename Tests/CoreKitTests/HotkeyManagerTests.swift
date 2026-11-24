import Foundation
import Testing
import CoreKit

private final class MockRegistration: HotkeyRegistration {
    let id: HotkeyID
    let combo: KeyCombo

    init(id: HotkeyID, combo: KeyCombo) {
        self.id = id
        self.combo = combo
    }
}

private final class MockHotkeyRegistrar: HotkeyRegistrar {
    var registerCallCount = 0
    var unregisterCallCount = 0
    var active: [MockRegistration] = []
    var unregisteredCombos: [KeyCombo] = []
    var registerError: Error?
    var unregisterError: Error?
    var unregisterFailuresRemaining = 0

    func register(_ combo: KeyCombo, id: HotkeyID) throws -> any HotkeyRegistration {
        registerCallCount += 1
        if let registerError {
            throw registerError
        }
        let registration = MockRegistration(id: id, combo: combo)
        active.append(registration)
        return registration
    }

    func unregister(_ registration: any HotkeyRegistration) throws {
        unregisterCallCount += 1
        if let unregisterError, unregisterFailuresRemaining != 0 {
            unregisterFailuresRemaining -= 1
            throw unregisterError
        }
        guard let registration = registration as? MockRegistration else {
            return
        }
        unregisteredCombos.append(registration.combo)
        active.removeAll { $0 === registration }
    }
}

private func combo(_ keyCode: UInt16, _ modifiers: KeyModifiers) throws -> KeyCombo {
    try KeyCombo(keyCode: keyCode, modifiers: modifiers)
}

@Test func managerDoesNotRegisterAnythingOnInitialization() {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)

    #expect(registrar.registerCallCount == 0)
    #expect(manager.registeredActions.isEmpty)
    #expect(manager.combo(for: .selectionTranslation) == nil)
}

@Test func managerRegistersAndUnregistersThroughInjectedRegistrar() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)
    let value = try combo(0x02, [.option])

    try manager.register(action: .selectionTranslation, combo: value)

    #expect(registrar.registerCallCount == 1)
    #expect(registrar.active.count == 1)
    #expect(registrar.active.first?.id == .selectionTranslation)
    #expect(manager.combo(for: .selectionTranslation) == value)
    #expect(manager.isRegistered(.selectionTranslation))

    try manager.unregister(action: .selectionTranslation)

    #expect(registrar.unregisterCallCount == 1)
    #expect(registrar.active.isEmpty)
    #expect(manager.combo(for: .selectionTranslation) == nil)
}

@Test func managerRejectsDuplicateCombinationWithinLingoBar() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)
    let value = try combo(0x02, [.option])

    try manager.register(action: .selectionTranslation, combo: value)

    do {
        try manager.register(action: .inputTranslation, combo: value)
        Issue.record("duplicate internal combination should fail")
    } catch let error as HotkeyError {
        #expect(error == .duplicateCombination)
    }
    #expect(registrar.registerCallCount == 1)
}

@Test func managerAllowsSamePhysicalKeyWithDifferentModifiers() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)

    try manager.register(action: .selectionTranslation, combo: try combo(0x02, [.option]))
    try manager.register(action: .inputTranslation, combo: try combo(0x02, [.command]))

    #expect(registrar.active.count == 2)
    #expect(manager.combo(for: .selectionTranslation) == (try combo(0x02, [.option])))
    #expect(manager.combo(for: .inputTranslation) == (try combo(0x02, [.command])))
}

@Test func replacementSucceedsAndRemovesOnlyThePreviousRegistration() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)
    let old = try combo(0x02, [.option])
    let new = try combo(0x00, [.option])

    try manager.register(action: .selectionTranslation, combo: old)
    try manager.register(action: .selectionTranslation, combo: new)

    #expect(registrar.registerCallCount == 2)
    #expect(registrar.unregisterCallCount == 1)
    #expect(registrar.unregisteredCombos == [old])
    #expect(registrar.active.count == 1)
    #expect(registrar.active.first?.combo == new)
    #expect(manager.combo(for: .selectionTranslation) == new)
}

@Test func failedReplacementPreservesTheExistingRegistration() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)
    let old = try combo(0x02, [.option])
    let new = try combo(0x00, [.option])

    try manager.register(action: .selectionTranslation, combo: old)
    registrar.registerError = HotkeyError.carbonConflict

    do {
        try manager.register(action: .selectionTranslation, combo: new)
        Issue.record("conflicting replacement should fail")
    } catch let error as HotkeyError {
        #expect(error == .carbonConflict)
    }

    #expect(manager.combo(for: .selectionTranslation) == old)
    #expect(registrar.active.count == 1)
    #expect(registrar.active.first?.combo == old)
    #expect(registrar.unregisterCallCount == 0)
}

@Test func unregistrationFailureDuringReplacementRollsBackTheNewRegistration() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)
    let old = try combo(0x02, [.option])
    let new = try combo(0x00, [.option])

    try manager.register(action: .selectionTranslation, combo: old)
    registrar.unregisterError = HotkeyError.carbonStatus(-50)
    registrar.unregisterFailuresRemaining = 1

    do {
        try manager.register(action: .selectionTranslation, combo: new)
        Issue.record("failed old unregistration should fail the replacement")
    } catch let error as HotkeyError {
        #expect(error == .unregistrationFailure)
    }

    #expect(manager.combo(for: .selectionTranslation) == old)
    #expect(registrar.active.count == 1)
    #expect(registrar.active.first?.combo == old)
}

@Test func explicitUnregisterIsIdempotent() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)

    try manager.register(action: .screenshotOCR, combo: try combo(0x01, [.option, .shift]))
    try manager.unregister(action: .screenshotOCR)
    try manager.unregister(action: .screenshotOCR)

    #expect(registrar.unregisterCallCount == 1)
    #expect(manager.combo(for: .screenshotOCR) == nil)
}

@Test func unknownActionsAreRejectedWithoutCallingRegistrar() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)
    let unknown = HotkeyAction(rawValue: "notARealAction")

    do {
        try manager.register(action: unknown, combo: try combo(0x02, [.option]))
        Issue.record("unknown action should fail")
    } catch let error as HotkeyError {
        #expect(error == .unknownAction)
    }

    do {
        try manager.unregister(action: unknown)
        Issue.record("unknown action should fail")
    } catch let error as HotkeyError {
        #expect(error == .unknownAction)
    }

    #expect(registrar.registerCallCount == 0)
    #expect(registrar.unregisterCallCount == 0)
}

@Test func registrarErrorsAreMappedToTypedErrors() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)

    registrar.registerError = HotkeyError.carbonStatus(-50)
    do {
        try manager.register(action: .selectionTranslation, combo: try combo(0x02, [.option]))
        Issue.record("expected failure")
    } catch let error as HotkeyError {
        #expect(error == .carbonStatus(-50))
    }

    registrar.registerError = NSError(domain: "test", code: 1)
    do {
        try manager.register(action: .selectionTranslation, combo: try combo(0x02, [.option]))
        Issue.record("expected failure")
    } catch let error as HotkeyError {
        #expect(error == .registrarFailure)
    }
}

@Test func registeredActionsAreStableAndSorted() throws {
    let registrar = MockHotkeyRegistrar()
    let manager = HotkeyManager(registrar: registrar)

    try manager.register(action: .screenshotTranslation, combo: try combo(0x01, [.option]))
    try manager.register(action: .inputTranslation, combo: try combo(0x00, [.option]))

    #expect(manager.registeredActions == [.inputTranslation, .screenshotTranslation])
}

@Test func carbonSignatureIsDocumentedFourCharCode() {
    #expect(CarbonHotkeyRegistrar.signature == 0x4C474252)
}