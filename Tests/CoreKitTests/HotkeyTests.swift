import Foundation
import Testing
import CoreKit

private func combo(_ keyCode: UInt16, _ modifiers: KeyModifiers) throws -> KeyCombo {
    try KeyCombo(keyCode: keyCode, modifiers: modifiers)
}

@Test func fiveDocumentedDefaultsAreRepresentedAndParsed() throws {
    #expect(HotkeyAction.allCases.count == 5)
    #expect(HotkeyAction.defaultCombos.count == 5)

    #expect(HotkeyAction.defaultCombos[.selectionTranslation] == (try combo(0x02, [.option])))
    #expect(HotkeyAction.defaultCombos[.inputTranslation] == (try combo(0x00, [.option])))
    #expect(HotkeyAction.defaultCombos[.screenshotTranslation] == (try combo(0x01, [.option])))
    #expect(HotkeyAction.defaultCombos[.screenshotOCR] == (try combo(0x01, [.option, .shift])))
    #expect(HotkeyAction.defaultCombos[.silentScreenshotOCR] == (try combo(0x08, [.option])))

    #expect(try KeyCombo(parsing: "Option+D") == (try combo(0x02, [.option])))
    #expect(try KeyCombo(parsing: "Option+A") == (try combo(0x00, [.option])))
    #expect(try KeyCombo(parsing: "Option+S") == (try combo(0x01, [.option])))
    #expect(try KeyCombo(parsing: "Shift+Option+S") == (try combo(0x01, [.option, .shift])))
    #expect(try KeyCombo(parsing: "Option+C") == (try combo(0x08, [.option])))
}

@Test func parsingAcceptsCanonicalWordsSymbolsAndAnyModifierOrder() throws {
    #expect(try KeyCombo(parsing: "⌥D") == (try combo(0x02, [.option])))
    #expect(try KeyCombo(parsing: "⇧⌥S") == (try combo(0x01, [.option, .shift])))
    #expect(try KeyCombo(parsing: "OPTION+shift+s") == (try combo(0x01, [.option, .shift])))
    #expect(try KeyCombo(parsing: " Shift + Option + S ") == (try combo(0x01, [.option, .shift])))
    #expect(try KeyCombo(parsing: "Option+Option+S") == (try combo(0x01, [.option])))
    #expect(try KeyCombo(parsing: "Cmd+Ctrl+Alt+Shift+K") == (try combo(0x28, [.command, .control, .option, .shift])))
}

@Test func displayAndParseRoundTripForEveryDefault() throws {
    for action in HotkeyAction.allCases {
        let value = try #require(HotkeyAction.defaultCombos[action])
        let reparsed = try KeyCombo(parsing: value.display)
        #expect(reparsed == value)
        #expect(reparsed.serialized == value.display)
    }

    let allModifiers = try combo(0x28, [.command, .control, .option, .shift])
    #expect(allModifiers.display == "Control+Option+Shift+Command+K")
    #expect(try KeyCombo(parsing: allModifiers.display) == allModifiers)
}

@Test func keyComboCodableUsesStablePhysicalRepresentation() throws {
    let value = try combo(0x01, [.option, .shift])
    let data = try JSONEncoder().encode(value)
    let json = try #require(String(data: data, encoding: .utf8))
    #expect(json.contains("\"keyCode\""))
    #expect(json.contains("\"modifiers\""))
    #expect(!json.contains("display"))
    #expect(!json.contains("Shift+Option+S"))

    let decoded = try JSONDecoder().decode(KeyCombo.self, from: data)
    #expect(decoded == value)
}

@Test func invalidShortcutInputsAreRejected() throws {
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "") }
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "D") }
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "Option") }
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "Option+Option") }
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "Option++D") }
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "Option+CapsLock+D") }
    #expect(throws: KeyComboError.self) { _ = try KeyCombo(parsing: "Option+NotAKey") }

    do {
        _ = try KeyCombo(parsing: "Option")
        Issue.record("modifier-only parse should fail")
    } catch let error as KeyComboError {
        #expect(error == .missingKey)
    }
}

@Test func keyComboRejectsMissingModifiersModifierOnlyAndUnsupportedBits() throws {
    do {
        _ = try KeyCombo(keyCode: 0x02, modifiers: [])
        Issue.record("shortcut without a modifier should fail")
    } catch let error as KeyComboError {
        #expect(error == .missingModifier)
    }

    do {
        _ = try KeyCombo(keyCode: 0x37, modifiers: [.option])
        Issue.record("modifier key should fail")
    } catch let error as KeyComboError {
        #expect(error == .modifierOnly)
    }

    do {
        _ = try KeyCombo(keyCode: 0xFFFF, modifiers: [.option])
        Issue.record("unknown physical key should fail")
    } catch let error as KeyComboError {
        #expect(error == .unsupportedKey("0xffff"))
    }

    do {
        _ = try KeyCombo(keyCode: 0x02, modifiers: KeyModifiers(rawValue: 1 << 10))
        Issue.record("unsupported modifier bit should fail")
    } catch let error as KeyComboError {
        #expect(error == .unsupportedModifier("0x400"))
    }
}

@Test func samePhysicalKeyWithDifferentModifiersIsNotDuplicateInTheModel() throws {
    let optionD = try combo(0x02, [.option])
    let commandD = try combo(0x02, [.command])
    #expect(optionD != commandD)
    #expect(optionD.keyCode == commandD.keyCode)
    #expect(optionD.modifiers != commandD.modifiers)
}

@Test func optionLetterAdvisoryIsScopedToOptionOnlyLetterCombos() throws {
    let optionD = try combo(0x02, [.option])
    #expect(HotkeyCompatibility.advisory(for: optionD) == HotkeyCompatibility.macOS15OptionLetterAdvisory)
    #expect(HotkeyCompatibility.advisory(for: try combo(0x02, [.option, .shift])) == nil)
    #expect(HotkeyCompatibility.advisory(for: try combo(0x24, [.option])) == nil)
}
