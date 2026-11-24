import Foundation

#if canImport(AppKit)
import AppKit
#endif

// MARK: - Recorded event

/// A key-down event reduced to the data the recorder needs. It contains no text,
/// so the recorder cannot accidentally store a user's typed characters.
public struct RecorderKeyEvent: Sendable, Equatable {
    public let keyCode: UInt16
    public let modifiers: KeyModifiers
    public let hasUnsupportedModifiers: Bool

    public init(
        keyCode: UInt16,
        modifiers: KeyModifiers,
        hasUnsupportedModifiers: Bool = false
    ) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.hasUnsupportedModifiers = hasUnsupportedModifiers
    }
}

public enum ShortcutRecordingError: Error, Equatable, Sendable {
    case missingModifier
    case modifierOnly
    case unsupportedModifier
    case unsupportedKey
}

extension ShortcutRecordingError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .missingModifier:
            return "Hold at least one of Command, Option, Control, or Shift"
        case .modifierOnly:
            return "Press a non-modifier key as well"
        case .unsupportedModifier:
            return "That modifier is not supported"
        case .unsupportedKey:
            return "That key is not supported for a global shortcut"
        }
    }
}

public enum ShortcutRecordingResult: Equatable, Sendable {
    case recorded(KeyCombo)
    case cancelled
    case rejected(ShortcutRecordingError)
}

// MARK: - Pure state machine

/// Recording state machine. It never touches AppKit, Carbon, the pasteboard, or
/// real keyboard events; callers feed it synthetic `RecorderKeyEvent` values.
///
/// Return/Enter is recorded when combined with a modifier. A bare Return/Enter
/// is rejected as `.missingModifier`; Escape always cancels, even with modifiers.
public final class ShortcutRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recording = false

    public init() {}

    public var isRecording: Bool {
        lock.lock()
        defer { lock.unlock() }
        return recording
    }

    public func beginRecording() {
        lock.lock()
        recording = true
        lock.unlock()
    }

    public func endRecording() {
        lock.lock()
        recording = false
        lock.unlock()
    }

    public func cancel() {
        endRecording()
    }

    /// Returns `nil` when not recording. A rejected event leaves the recorder
    /// active so the user can try another combination.
    public func handle(_ event: RecorderKeyEvent) -> ShortcutRecordingResult? {
        lock.lock()
        defer { lock.unlock() }

        guard recording else {
            return nil
        }

        if event.keyCode == KeyCode.escape {
            recording = false
            return .cancelled
        }
        if event.hasUnsupportedModifiers {
            return .rejected(.unsupportedModifier)
        }
        if KeyCode.isModifierKey(event.keyCode) {
            return .rejected(.modifierOnly)
        }
        if event.modifiers.isEmpty {
            return .rejected(.missingModifier)
        }

        do {
            let combo = try KeyCombo(keyCode: event.keyCode, modifiers: event.modifiers)
            recording = false
            return .recorded(combo)
        } catch let error as KeyComboError {
            switch error {
            case .unsupportedModifier:
                return .rejected(.unsupportedModifier)
            case .missingModifier:
                return .rejected(.missingModifier)
            case .modifierOnly:
                return .rejected(.modifierOnly)
            case .unsupportedKey, .malformed, .missingKey:
                return .rejected(.unsupportedKey)
            }
        } catch {
            return .rejected(.unsupportedKey)
        }
    }
}

// MARK: - Event source boundary

/// Injectable event source. The AppKit implementation is the only production
/// adapter; tests use an in-memory source and never install an NSEvent monitor.
public protocol ShortcutEventSource: AnyObject {
    /// Starts delivering key-down events. The handler returns `true` when the
    /// event was consumed and should not reach the rest of the application.
    func start(handler: @escaping (RecorderKeyEvent) -> Bool)
    func stop()
}

/// Coordinates a recorder with an explicitly started event source. Constructing
/// this type starts nothing.
public final class ShortcutRecordingController: @unchecked Sendable {
    public let recorder: ShortcutRecorder
    private var source: ShortcutEventSource?

    public init(recorder: ShortcutRecorder = ShortcutRecorder()) {
        self.recorder = recorder
    }

    @discardableResult
    public func beginRecording(using source: ShortcutEventSource) -> Bool {
        guard !recorder.isRecording else {
            return false
        }

        self.source = source
        recorder.beginRecording()
        source.start { [weak self] event in
            guard let self else { return false }
            return self.receive(event)
        }
        return true
    }

    public func cancel() {
        recorder.cancel()
        stopSource()
    }

    public func endRecording() {
        recorder.endRecording()
        stopSource()
    }

    private func receive(_ event: RecorderKeyEvent) -> Bool {
        guard let result = recorder.handle(event) else {
            return false
        }

        switch result {
        case .rejected:
            return true
        case .recorded, .cancelled:
            stopSource()
            return true
        }
    }

    private func stopSource() {
        source?.stop()
        source = nil
    }
}

// MARK: - AppKit adapter

#if canImport(AppKit)
/// Local key-down monitor for the future settings window. `start` is only called
/// through an explicit user action; no monitor is installed by this task.
public final class AppKitShortcutEventSource: ShortcutEventSource {
    private var monitor: Any?

    public init() {}

    deinit {
        stop()
    }

    public func start(handler: @escaping (RecorderKeyEvent) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            var modifiers: KeyModifiers = []
            if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
            if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
            if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
            if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }

            let unsupported = event.modifierFlags.contains(.capsLock)
                || event.modifierFlags.contains(.function)
            let keyEvent = RecorderKeyEvent(
                keyCode: event.keyCode,
                modifiers: modifiers,
                hasUnsupportedModifiers: unsupported
            )
            return handler(keyEvent) ? nil : event
        }
    }

    public func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
#endif