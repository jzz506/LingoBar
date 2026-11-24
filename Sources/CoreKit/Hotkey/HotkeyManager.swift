import Foundation
import Carbon

// MARK: - Physical key codes

/// Physical macOS virtual key codes and their canonical, layout-independent labels.
///
/// These are hardware key positions, not localized characters. A shortcut recorded
/// as `Option+D` stays on the physical D key regardless of the active input source.
public enum KeyCode {
    public static let escape: UInt16 = 0x35
    public static let returnKey: UInt16 = 0x24
    public static let keypadEnter: UInt16 = 0x4C

    private static let labels: [UInt16: String] = [
        0x00: "A", 0x0B: "B", 0x08: "C", 0x02: "D", 0x0E: "E",
        0x03: "F", 0x05: "G", 0x04: "H", 0x22: "I", 0x26: "J",
        0x28: "K", 0x25: "L", 0x2E: "M", 0x2D: "N", 0x1F: "O",
        0x23: "P", 0x0C: "Q", 0x0F: "R", 0x01: "S", 0x11: "T",
        0x20: "U", 0x09: "V", 0x0D: "W", 0x07: "X", 0x10: "Y",
        0x06: "Z",
        0x1D: "0", 0x12: "1", 0x13: "2", 0x14: "3", 0x15: "4",
        0x17: "5", 0x16: "6", 0x1A: "7", 0x1C: "8", 0x19: "9",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4",
        0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
        0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        0x31: "Space", 0x24: "Return", 0x4C: "KeypadEnter", 0x30: "Tab",
        0x35: "Escape", 0x33: "Delete", 0x75: "ForwardDelete",
        0x7B: "Left", 0x7C: "Right", 0x7D: "Down", 0x7E: "Up",
        0x73: "Home", 0x77: "End", 0x74: "PageUp", 0x79: "PageDown"
    ]

    private static let codes: [String: UInt16] = {
        var result: [String: UInt16] = [:]
        for (code, label) in labels {
            result[label.uppercased()] = code
        }
        result["ENTER"] = returnKey
        result["ESC"] = escape
        result["BACKSPACE"] = 0x33
        result["SPACE"] = 0x31
        result["PAGEUP"] = 0x74
        result["PAGEDOWN"] = 0x79
        return result
    }()

    public static let modifierKeyCodes: Set<UInt16> = [
        0x36, 0x37, // right/left Command
        0x38, 0x3C, // right/left Shift
        0x3A, 0x3D, // right/left Option
        0x3B, 0x3E  // right/left Control
    ]

    public static func label(for code: UInt16) -> String? {
        labels[code]
    }

    public static func code(for label: String) -> UInt16? {
        codes[label.uppercased()]
    }

    public static func isModifierKey(_ code: UInt16) -> Bool {
        modifierKeyCodes.contains(code)
    }

    public static func isReturnOrEnter(_ code: UInt16) -> Bool {
        code == returnKey || code == keypadEnter
    }
}

// MARK: - Modifiers

/// The four modifiers LingoBar supports for global shortcuts.
public struct KeyModifiers: OptionSet, Codable, Sendable, Hashable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let control = KeyModifiers(rawValue: 1 << 2)
    public static let shift = KeyModifiers(rawValue: 1 << 3)

    public static let supported: KeyModifiers = [.command, .option, .control, .shift]

    /// Carbon's modifier mask. The values are intentionally kept in the adapter
    /// boundary so `KeyCombo` remains a layout-independent model.
    public var carbonFlags: UInt32 {
        var flags: UInt32 = 0
        if contains(.command) { flags |= UInt32(cmdKey) }
        if contains(.option) { flags |= UInt32(optionKey) }
        if contains(.control) { flags |= UInt32(controlKey) }
        if contains(.shift) { flags |= UInt32(shiftKey) }
        return flags
    }

    public var isEmpty: Bool {
        rawValue == 0
    }

    public var hasUnsupportedBits: Bool {
        rawValue & ~Self.supported.rawValue != 0
    }

    public var displayOrder: [KeyModifiers] {
        [.control, .option, .shift, .command].filter { contains($0) }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: try container.decode(UInt32.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

// MARK: - KeyCombo

public enum KeyComboError: Error, Equatable, Sendable {
    case malformed(String)
    case missingModifier
    case missingKey
    case modifierOnly
    case unsupportedModifier(String)
    case unsupportedKey(String)
}

extension KeyComboError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .malformed(reason):
            return "Malformed shortcut: \(reason)"
        case .missingModifier:
            return "A global shortcut needs at least one modifier"
        case .missingKey:
            return "A shortcut needs a non-modifier key"
        case .modifierOnly:
            return "Modifier-only shortcuts are not supported"
        case let .unsupportedModifier(modifier):
            return "Unsupported modifier: \(modifier)"
        case let .unsupportedKey(key):
            return "Unsupported key: \(key)"
        }
    }
}

/// A physical key plus Command/Option/Control/Shift modifiers.
///
/// The initializer validates the physical key and requires at least one modifier;
/// therefore every `KeyCombo` is suitable for a global shortcut. `Codable` uses a
/// stable `{ keyCode, modifiers }` representation, not localized display text.
public struct KeyCombo: Codable, Sendable, Equatable, Hashable, CustomStringConvertible {
    public let keyCode: UInt16
    public let modifiers: KeyModifiers

    public init(keyCode: UInt16, modifiers: KeyModifiers) throws {
        if KeyCode.isModifierKey(keyCode) {
            throw KeyComboError.modifierOnly
        }
        guard KeyCode.label(for: keyCode) != nil else {
            throw KeyComboError.unsupportedKey("0x\(String(keyCode, radix: 16))")
        }
        guard !modifiers.isEmpty else {
            throw KeyComboError.missingModifier
        }
        guard !modifiers.hasUnsupportedBits else {
            throw KeyComboError.unsupportedModifier("0x\(String(modifiers.rawValue, radix: 16))")
        }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public init(parsing string: String) throws {
        self = try Self.parse(string)
    }

    /// Parses canonical word form (`Option+D`, `Shift+Option+S`) and the common
    /// symbol aliases (`⌥D`, `⇧⌥S`). Modifier order is not significant.
    public static func parse(_ string: String) throws -> KeyCombo {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw KeyComboError.malformed("empty string")
        }

        let expanded = expandSymbolModifiers(trimmed)
        let rawParts = expanded.split(separator: "+", omittingEmptySubsequences: false)
        guard rawParts.count >= 2 else {
            throw isModifierToken(trimmed) ? KeyComboError.missingKey : KeyComboError.missingModifier
        }

        let tokens = rawParts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !tokens.contains(where: \.isEmpty) else {
            throw KeyComboError.malformed("empty component")
        }

        let keyToken = tokens.last ?? ""
        guard isModifierToken(keyToken) == false else {
            throw KeyComboError.missingKey
        }

        var modifiers: KeyModifiers = []
        for token in tokens.dropLast() {
            switch modifier(for: token) {
            case .some(let modifier):
                modifiers.insert(modifier)
            case .none:
                throw KeyComboError.unsupportedModifier(token)
            }
        }

        guard !modifiers.isEmpty else {
            throw KeyComboError.missingModifier
        }
        guard let keyCode = KeyCode.code(for: keyToken) else {
            throw KeyComboError.unsupportedKey(keyToken)
        }

        return try KeyCombo(keyCode: keyCode, modifiers: modifiers)
    }

    public var display: String {
        let modifierNames = modifiers.displayOrder.map { Self.name(for: $0) }
        let keyName = KeyCode.label(for: keyCode) ?? "Key\(keyCode)"
        return (modifierNames + [keyName]).joined(separator: "+")
    }

    public var description: String {
        display
    }

    public var serialized: String {
        display
    }

    private static func name(for modifier: KeyModifiers) -> String {
        switch modifier {
        case .command: return "Command"
        case .option: return "Option"
        case .control: return "Control"
        case .shift: return "Shift"
        default: return "Unknown"
        }
    }

    private static func isModifierToken(_ token: String) -> Bool {
        modifier(for: token) != nil
    }

    /// Converts the symbol-heavy form macOS displays (`⇧⌥S`) into tokens.
    private static func expandSymbolModifiers(_ value: String) -> String {
        guard value.contains("+") == false,
              value.contains(where: { "⌘⌥⌃⇧".contains($0) }) else {
            return value
        }

        var tokens: [String] = []
        var key = ""
        for character in value {
            if "⌘⌥⌃⇧".contains(character) {
                if !key.isEmpty {
                    tokens.append(key)
                    key = ""
                }
                tokens.append(String(character))
            } else {
                key.append(character)
            }
        }
        if !key.isEmpty {
            tokens.append(key)
        }
        return tokens.joined(separator: "+")
    }

    private static func modifier(for token: String) -> KeyModifiers? {
        switch token.lowercased() {
        case "cmd", "command", "⌘":
            return .command
        case "opt", "option", "alt", "⌥":
            return .option
        case "ctrl", "control", "⌃":
            return .control
        case "shift", "⇧":
            return .shift
        default:
            return nil
        }
    }

    private enum CodingKeys: String, CodingKey {
        case keyCode
        case modifiers
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let keyCode = try container.decode(UInt16.self, forKey: .keyCode)
        let modifiers = try container.decode(KeyModifiers.self, forKey: .modifiers)
        try self.init(keyCode: keyCode, modifiers: modifiers)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyCode, forKey: .keyCode)
        try container.encode(modifiers, forKey: .modifiers)
    }
}

// MARK: - Compatibility advisory

/// A settings-facing warning, not a remapping mechanism. LingoBar never changes
/// the user's shortcut silently or edits the system input source.
public enum HotkeyCompatibility {
    public static let macOS15OptionLetterAdvisory =
        "On macOS 15, some Option+letter shortcuts may conflict with the system input source. Use Control+letter or adjust the input source in System Settings."

    public static func advisory(for combo: KeyCombo) -> String? {
        guard combo.modifiers == [.option],
              let label = KeyCode.label(for: combo.keyCode),
              label.count == 1,
              label.first?.isLetter == true else {
            return nil
        }
        return macOS15OptionLetterAdvisory
    }
}

// MARK: - Actions and defaults

/// A stable global-shortcut action. Unknown actions are representable so callers
/// receive a typed `.unknownAction` error instead of a crash.
public struct HotkeyAction: Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let selectionTranslation = HotkeyAction(rawValue: "selectionTranslation")
    public static let inputTranslation = HotkeyAction(rawValue: "inputTranslation")
    public static let screenshotTranslation = HotkeyAction(rawValue: "screenshotTranslation")
    public static let screenshotOCR = HotkeyAction(rawValue: "screenshotOCR")
    public static let silentScreenshotOCR = HotkeyAction(rawValue: "silentScreenshotOCR")

    public static let allCases: [HotkeyAction] = [
        .selectionTranslation,
        .inputTranslation,
        .screenshotTranslation,
        .screenshotOCR,
        .silentScreenshotOCR
    ]

    public var isKnown: Bool {
        Self.allCases.contains(self)
    }

    /// Configuration defaults only. Nothing registers these automatically.
    public static let defaultCombos: [HotkeyAction: KeyCombo] = [
        .selectionTranslation: defaultCombo(0x02, [.option]),       // Option+D
        .inputTranslation: defaultCombo(0x00, [.option]),           // Option+A
        .screenshotTranslation: defaultCombo(0x01, [.option]),      // Option+S
        .screenshotOCR: defaultCombo(0x01, [.option, .shift]),      // Shift+Option+S
        .silentScreenshotOCR: defaultCombo(0x08, [.option])         // Option+C
    ]

    private static func defaultCombo(_ keyCode: UInt16, _ modifiers: KeyModifiers) -> KeyCombo {
        do {
            return try KeyCombo(keyCode: keyCode, modifiers: modifiers)
        } catch {
            preconditionFailure("Invalid built-in shortcut definition: \(error)")
        }
    }
}

// MARK: - Errors and registrar

public enum HotkeyError: Error, Equatable, Sendable {
    case unknownAction
    case invalidCombination
    case duplicateCombination
    case carbonConflict
    case carbonStatus(OSStatus)
    case registrarFailure
    case unregistrationFailure
}

extension HotkeyError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknownAction:
            return "Unknown hotkey action"
        case .invalidCombination:
            return "Invalid hotkey combination"
        case .duplicateCombination:
            return "The shortcut is already assigned to another LingoBar action"
        case .carbonConflict:
            return "The shortcut is already used by macOS or another application"
        case let .carbonStatus(status):
            return "Carbon hotkey operation failed (OSStatus \(status))"
        case .registrarFailure:
            return "The hotkey registrar failed"
        case .unregistrationFailure:
            return "Failed to unregister the existing hotkey"
        }
    }
}

/// A successful registration handle. The handle keeps the Carbon reference alive
/// without exposing it outside the adapter.
public protocol HotkeyRegistration: AnyObject {
    var id: HotkeyID { get }
}

public protocol HotkeyRegistrar: AnyObject {
    func register(_ combo: KeyCombo, id: HotkeyID) throws -> any HotkeyRegistration
    func unregister(_ registration: any HotkeyRegistration) throws
}

/// Stable Carbon IDs, one per P0 action.
public enum HotkeyID: UInt32, Codable, Sendable, CaseIterable {
    case selectionTranslation = 1
    case inputTranslation = 2
    case screenshotTranslation = 3
    case screenshotOCR = 4
    case silentScreenshotOCR = 5
}

// MARK: - Manager

/// Action-to-combo registry with replacement safety.
///
/// The manager never registers anything in `init`. Tests inject a mock registrar;
/// the production Carbon adapter is compiled but not invoked by this task.
public final class HotkeyManager: @unchecked Sendable {
    private struct Registration {
        let combo: KeyCombo
        let handle: any HotkeyRegistration
    }

    private let registrar: HotkeyRegistrar
    private let lock = NSLock()
    private var registrations: [HotkeyAction: Registration] = [:]

    public init(registrar: HotkeyRegistrar) {
        self.registrar = registrar
    }

    public func register(action: HotkeyAction, combo: KeyCombo) throws {
        guard action.isKnown else {
            throw HotkeyError.unknownAction
        }
        try validate(combo)

        lock.lock()
        defer { lock.unlock() }

        if let existing = registrations[action], existing.combo == combo {
            return
        }
        if registrations.contains(where: { $0.key != action && $0.value.combo == combo }) {
            throw HotkeyError.duplicateCombination
        }

        let handle: any HotkeyRegistration
        do {
            handle = try registrar.register(combo, id: Self.id(for: action))
        } catch let error as HotkeyError {
            throw error
        } catch {
            throw HotkeyError.registrarFailure
        }

        if let previous = registrations[action] {
            do {
                try registrar.unregister(previous.handle)
            } catch {
                try? registrar.unregister(handle)
                throw HotkeyError.unregistrationFailure
            }
        }

        registrations[action] = Registration(combo: combo, handle: handle)
    }

    public func unregister(action: HotkeyAction) throws {
        guard action.isKnown else {
            throw HotkeyError.unknownAction
        }

        lock.lock()
        defer { lock.unlock() }

        guard let registration = registrations[action] else {
            return
        }
        do {
            try registrar.unregister(registration.handle)
        } catch let error as HotkeyError {
            throw error
        } catch {
            throw HotkeyError.unregistrationFailure
        }
        registrations[action] = nil
    }

    public func combo(for action: HotkeyAction) -> KeyCombo? {
        lock.lock()
        defer { lock.unlock() }
        return registrations[action]?.combo
    }

    public var registeredActions: [HotkeyAction] {
        lock.lock()
        defer { lock.unlock() }
        return registrations.keys.sorted { $0.rawValue < $1.rawValue }
    }

    public func isRegistered(_ action: HotkeyAction) -> Bool {
        combo(for: action) != nil
    }

    public func validate(_ combo: KeyCombo) throws {
        guard !combo.modifiers.isEmpty,
              !combo.modifiers.hasUnsupportedBits,
              KeyCode.label(for: combo.keyCode) != nil else {
            throw HotkeyError.invalidCombination
        }
    }

    private static func id(for action: HotkeyAction) -> HotkeyID {
        switch action {
        case .selectionTranslation: return .selectionTranslation
        case .inputTranslation: return .inputTranslation
        case .screenshotTranslation: return .screenshotTranslation
        case .screenshotOCR: return .screenshotOCR
        case .silentScreenshotOCR: return .silentScreenshotOCR
        default:
            preconditionFailure("Unknown action has no stable hotkey ID")
        }
    }
}

// MARK: - Carbon adapter

private let carbonHotKeyHandler: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return noErr }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, let id = HotkeyID(rawValue: hotKeyID.id) else {
        return noErr
    }
    let registrar = Unmanaged<CarbonHotkeyRegistrar>
        .fromOpaque(userData)
        .takeUnretainedValue()
    registrar.onHotKey?(id)
    return noErr
}

/// Production Carbon adapter. Constructing it installs the event handler; this
/// task never constructs or invokes it.
public final class CarbonHotkeyRegistrar: HotkeyRegistrar {
    /// `LGBR` as a big-endian FourCC.
    public static let signature: OSType = 0x4C474252

    /// Optional dispatch hook for the future coordinator. P0-003 does not invoke it.
    public var onHotKey: ((HotkeyID) -> Void)?

    private var eventHandler: EventHandlerRef?

    public init() throws {
        self.eventHandler = nil
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var handler: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            carbonHotKeyHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
        guard status == noErr, let handler else {
            throw HotkeyError.carbonStatus(status)
        }
        self.eventHandler = handler
    }

    deinit {
        if let eventHandler {
            RemoveEventHandler(eventHandler)
        }
    }

    public func register(_ combo: KeyCombo, id: HotkeyID) throws -> any HotkeyRegistration {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id.rawValue)
        let status = RegisterEventHotKey(
            UInt32(combo.keyCode),
            combo.modifiers.carbonFlags,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if status == eventHotKeyExistsErr {
            throw HotkeyError.carbonConflict
        }
        guard status == noErr, let hotKeyRef else {
            throw HotkeyError.carbonStatus(status)
        }
        return CarbonHotkeyRegistration(id: id, ref: hotKeyRef)
    }

    public func unregister(_ registration: any HotkeyRegistration) throws {
        guard let registration = registration as? CarbonHotkeyRegistration else {
            throw HotkeyError.invalidCombination
        }
        let status = UnregisterEventHotKey(registration.ref)
        guard status == noErr else {
            throw HotkeyError.carbonStatus(status)
        }
    }
}

private final class CarbonHotkeyRegistration: HotkeyRegistration {
    let id: HotkeyID
    let ref: EventHotKeyRef

    init(id: HotkeyID, ref: EventHotKeyRef) {
        self.id = id
        self.ref = ref
    }
}
