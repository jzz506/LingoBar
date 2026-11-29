import ApplicationServices
import AppKit
import Foundation

// MARK: - Errors

/// Typed failures for selection acquisition. None of these descriptions contain
/// selected text or clipboard contents.
public enum SelectionCaptureError: Error, Equatable, Sendable, LocalizedError {
    case noSelection
    case permissionDenied
    case secureInput
    case timeout
    case focusChanged
    case clipboardFallbackDisabled
    case clipboardSnapshotUnavailable
    case clipboardReadFailed
    case concurrentClipboardModification
    case copyCommandFailed
    case clipboardRestoreFailed
    case accessibilityFailure(Int32)

    public var errorDescription: String? {
        switch self {
        case .noSelection:
            return L10n.noSelection
        case .permissionDenied:
            return L10n.accessibilityPermissionRequired
        case .secureInput:
            return L10n.secureInputActive
        case .timeout:
            return L10n.selectionTimedOut
        case .focusChanged:
            return L10n.frontmostChanged
        case .clipboardFallbackDisabled:
            return L10n.clipboardFallbackDisabled
        case .clipboardSnapshotUnavailable:
            return L10n.clipboardUnsafe
        case .clipboardReadFailed:
            return L10n.copiedTextUnreadable
        case .concurrentClipboardModification:
            return L10n.clipboardChanged
        case .copyCommandFailed:
            return L10n.copyCommandFailed
        case .clipboardRestoreFailed:
            return L10n.clipboardRestoreFailed
        case let .accessibilityFailure(code):
            return L10n.accessibilityRequestFailedDetail(code)
        }
    }
}

// MARK: - AX abstraction

/// A testable handle for an accessibility element. Production wraps `AXUIElement`;
/// tests use an inert value and never touch real applications.
public protocol AccessibilityElement: AnyObject {}

@MainActor
public protocol AccessibilitySelecting: AnyObject {
    /// Prompt must always be false in LingoBar. This API only checks status.
    func isTrusted() -> Bool
    func frontmostApplicationPID() -> pid_t?
    func focusedElement() throws -> (any AccessibilityElement)?
    func selectedText(of element: any AccessibilityElement) throws -> String?
    func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange?
    func value(of element: any AccessibilityElement) throws -> String?
}

@MainActor
public final class SystemAccessibilityElement: AccessibilityElement {
    let element: AXUIElement

    init(_ element: AXUIElement) {
        self.element = element
    }
}

/// Real AX adapter. It never shows a permission prompt and never touches the
/// pasteboard.
@MainActor
public final class SystemAccessibilityClient: AccessibilitySelecting {
    public static let messagingTimeout: Float = 0.1

    public init() {}

    // The SDK exposes AXTrustedCheckOptionPrompt as a mutable C global, which
    // Swift 6 rejects in concurrently-executed code. The literal below is the
    // documented key name; prompt=false means this call only checks status.
    private static let trustedCheckPromptKey = "AXTrustedCheckOptionPrompt"

    public func isTrusted() -> Bool {
        let options = [Self.trustedCheckPromptKey: false] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func frontmostApplicationPID() -> pid_t? {
        NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    public func focusedElement() throws -> (any AccessibilityElement)? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, Self.messagingTimeout)

        guard let raw = try copyAttribute(system, kAXFocusedUIElementAttribute) else {
            return nil
        }
        guard CFGetTypeID(raw) == AXUIElementGetTypeID() else {
            return nil
        }
        let element = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        return SystemAccessibilityElement(element)
    }

    public func selectedText(of element: any AccessibilityElement) throws -> String? {
        guard let raw = try copyAttribute(axElement(from: element), kAXSelectedTextAttribute) else {
            return nil
        }
        return string(from: raw)
    }

    public func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange? {
        guard let raw = try copyAttribute(axElement(from: element), kAXSelectedTextRangeAttribute),
              CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        let axValue: AXValue = unsafeDowncast(raw, to: AXValue.self)
        guard AXValueGetType(axValue) == .cfRange else {
            return nil
        }

        var range = CFRange()
        guard AXValueGetValue(axValue, .cfRange, &range),
              range.location >= 0,
              range.length > 0 else {
            return nil
        }
        return NSRange(location: range.location, length: range.length)
    }

    public func value(of element: any AccessibilityElement) throws -> String? {
        guard let raw = try copyAttribute(axElement(from: element), kAXValueAttribute) else {
            return nil
        }
        return string(from: raw)
    }

    private func axElement(from element: any AccessibilityElement) -> AXUIElement {
        (element as! SystemAccessibilityElement).element
    }

    private func string(from raw: CFTypeRef) -> String? {
        if let text = raw as? String {
            return text
        }
        if let attributed = raw as? NSAttributedString {
            return attributed.string
        }
        return nil
    }

    private func copyAttribute(_ element: AXUIElement, _ attribute: String) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        switch status {
        case .success:
            return value
        case .noValue, .attributeUnsupported, .illegalArgument, .invalidUIElement:
            return nil
        case .apiDisabled:
            throw SelectionCaptureError.permissionDenied
        case .cannotComplete:
            throw SelectionCaptureError.timeout
        default:
            throw SelectionCaptureError.accessibilityFailure(status.rawValue)
        }
    }
}

// MARK: - Reader

/// AX-first selection acquisition with focus checks. It deliberately has no
/// pasteboard dependency; clipboard fallback is a separate opt-in component.
@MainActor
public final class SelectionReader {
    private let accessibility: AccessibilitySelecting

    public init(accessibility: AccessibilitySelecting = SystemAccessibilityClient()) {
        self.accessibility = accessibility
    }

    public func readSelection() throws -> String {
        let initialPID = accessibility.frontmostApplicationPID()

        guard accessibility.isTrusted() else {
            throw SelectionCaptureError.permissionDenied
        }
        guard let initialPID else {
            throw SelectionCaptureError.focusChanged
        }
        try ensureFocus(initialPID)

        let element: any AccessibilityElement
        do {
            guard let focused = try accessibility.focusedElement() else {
                // An invalid focused element can be a focus change. Recheck
                // before settling on noSelection.
                try ensureFocus(initialPID)
                throw SelectionCaptureError.noSelection
            }
            element = focused
        } catch let error as SelectionCaptureError {
            throw error
        } catch {
            throw SelectionCaptureError.accessibilityFailure(-1)
        }

        do {
            if let selected = try accessibility.selectedText(of: element),
               isUsable(selected) {
                try ensureFocus(initialPID)
                return selected
            }

            if let range = try accessibility.selectedTextRange(of: element),
               let value = try accessibility.value(of: element),
               let extracted = extract(range: range, from: value),
               isUsable(extracted) {
                try ensureFocus(initialPID)
                return extracted
            }
        } catch let error as SelectionCaptureError {
            throw error
        } catch {
            throw SelectionCaptureError.accessibilityFailure(-1)
        }

        try ensureFocus(initialPID)
        throw SelectionCaptureError.noSelection
    }

    private func ensureFocus(_ pid: pid_t) throws {
        guard accessibility.frontmostApplicationPID() == pid else {
            throw SelectionCaptureError.focusChanged
        }
    }

    private func isUsable(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func extract(range: NSRange, from value: String) -> String? {
        guard range.location != NSNotFound,
              range.location >= 0,
              range.length > 0 else {
            return nil
        }
        let nsValue = value as NSString
        guard range.location <= nsValue.length,
              range.length <= nsValue.length - range.location else {
            return nil
        }
        return nsValue.substring(with: range)
    }
}