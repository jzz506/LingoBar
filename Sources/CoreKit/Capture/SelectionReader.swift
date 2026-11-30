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
    /// The element or application exposes no AX text attribute at all
    /// (`attributeUnsupported`), which is different from "nothing selected".
    case unsupportedApplication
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
        case .unsupportedApplication:
            return L10n.selectionUnsupportedApplicationDetail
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

    /// Stable, text-free label for diagnostics. Never contains selected text,
    /// clipboard contents, or credentials.
    public var diagnosticLabel: String {
        switch self {
        case .noSelection: "noSelection"
        case .permissionDenied: "permissionDenied"
        case .secureInput: "secureInput"
        case .timeout: "timeout"
        case .focusChanged: "focusChanged"
        case .unsupportedApplication: "unsupportedApplication"
        case .clipboardFallbackDisabled: "clipboardFallbackDisabled"
        case .clipboardSnapshotUnavailable: "clipboardSnapshotUnavailable"
        case .clipboardReadFailed: "clipboardReadFailed"
        case .concurrentClipboardModification: "concurrentClipboardModification"
        case .copyCommandFailed: "copyCommandFailed"
        case .clipboardRestoreFailed: "clipboardRestoreFailed"
        case let .accessibilityFailure(code): "accessibilityFailure(\(code))"
        }
    }
}

// MARK: - AX abstraction

/// A testable handle for an accessibility element. Production wraps `AXUIElement`;
/// tests use an inert value and never touch real applications.
public protocol AccessibilityElement: AnyObject {
    /// Owning process of the element, when known.
    var processIdentifier: pid_t? { get }
}

public extension AccessibilityElement {
    var processIdentifier: pid_t? { nil }
}

@MainActor
public protocol AccessibilitySelecting: AnyObject {
    /// Prompt must always be false in LingoBar. This API only checks status.
    func isTrusted() -> Bool
    /// Live system-wide frontmost PID. Clipboard fallback still uses this.
    func frontmostApplicationPID() -> pid_t?
    /// Focused element inside one application process. Primary path: the
    /// system-wide query cannot complete on recent macOS releases.
    func focusedElement(appPID pid: pid_t) throws -> (any AccessibilityElement)?
    /// Compatibility fallback for systems where the app-scoped query fails.
    func focusedElementSystemWide() throws -> (any AccessibilityElement)?
    func role(of element: any AccessibilityElement) throws -> String?
    func selectedText(of element: any AccessibilityElement) throws -> String?
    func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange?
    func value(of element: any AccessibilityElement) throws -> String?
}

public extension AccessibilitySelecting {
    func role(of element: any AccessibilityElement) throws -> String? { nil }
}

@MainActor
public final class SystemAccessibilityElement: AccessibilityElement {
    let element: AXUIElement
    public let processIdentifier: pid_t?

    init(_ element: AXUIElement) {
        self.element = element
        var pid: pid_t = 0
        if AXUIElementGetPid(element, &pid) == .success {
            self.processIdentifier = pid
        } else {
            self.processIdentifier = nil
        }
    }
}

/// Real AX adapter. It never shows a permission prompt and never touches the
/// pasteboard.
@MainActor
public final class SystemAccessibilityClient: AccessibilitySelecting {
    public static let messagingTimeout: Float = 0.1

    private let ownProcessIdentifier: pid_t

    public init(ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier) {
        self.ownProcessIdentifier = ownProcessIdentifier
    }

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

    public func focusedElement(appPID pid: pid_t) throws -> (any AccessibilityElement)? {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, Self.messagingTimeout)
        guard let element = try focusedElement(of: application),
              element.processIdentifier != ownProcessIdentifier else {
            return nil
        }
        return element
    }

    public func focusedElementSystemWide() throws -> (any AccessibilityElement)? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, Self.messagingTimeout)
        guard let element = try focusedElement(of: system),
              element.processIdentifier != ownProcessIdentifier else {
            return nil
        }
        return element
    }

    public func role(of element: any AccessibilityElement) throws -> String? {
        guard let raw = try copyAttribute(axElement(from: element), kAXRoleAttribute) else {
            return nil
        }
        return raw as? String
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
              range.length >= 0 else {
            return nil
        }
        // A zero-length range is still positive evidence that the element
        // supports AX text selection; the reader maps it to noSelection.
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

    private func focusedElement(of root: AXUIElement) throws -> (any AccessibilityElement)? {
        var raw: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            root,
            kAXFocusedUIElementAttribute as CFString,
            &raw
        )
        switch status {
        case .success:
            break
        case .noValue, .attributeUnsupported, .illegalArgument, .invalidUIElement:
            return nil
        case .apiDisabled:
            throw SelectionCaptureError.permissionDenied
        case .cannotComplete:
            throw SelectionCaptureError.timeout
        default:
            throw SelectionCaptureError.accessibilityFailure(status.rawValue)
        }
        guard let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else {
            return nil
        }
        let element = unsafeDowncast(raw, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        return SystemAccessibilityElement(element)
    }

    private func copyAttribute(_ element: AXUIElement, _ attribute: String) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        switch status {
        case .success:
            return value
        case .noValue:
            return nil
        case .attributeUnsupported, .illegalArgument:
            throw SelectionCaptureError.unsupportedApplication
        case .invalidUIElement:
            throw SelectionCaptureError.focusChanged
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
/// pasteboard dependency; clipboard fallback is a separate opt-in component that
/// stays disabled in this build.
///
/// Diagnostics record only the stage, AX error code, element role and text
/// length. They never record selected text or clipboard contents.
@MainActor
public final class SelectionReader {
    private let accessibility: AccessibilitySelecting
    private let frontmost: any FrontmostApplicationProviding
    private let log: Log

    public init(
        accessibility: AccessibilitySelecting = SystemAccessibilityClient(),
        frontmost: (any FrontmostApplicationProviding)? = nil,
        log: Log = Log(category: "selection", buffer: .shared)
    ) {
        self.accessibility = accessibility
        self.frontmost = frontmost ?? FrontmostApplicationTracker()
        self.log = log
    }

    public func readSelection() throws -> String {
        guard accessibility.isTrusted() else {
            log.warning("selection.read stage=trust result=permissionDenied")
            throw SelectionCaptureError.permissionDenied
        }
        guard let targetPID = frontmost.frontmostApplicationPID() else {
            log.warning("selection.read stage=target result=noFrontmostApplication")
            throw SelectionCaptureError.focusChanged
        }
        log.debug("selection.read stage=target pid=\(targetPID)")
        try ensureFocus(targetPID, stage: "preflight")

        do {
            let element = try resolveFocusedElement(targetPID: targetPID)
            let text = try extractSelection(from: element, targetPID: targetPID)
            log.info("selection.read stage=result length=\(text.count)")
            return text
        } catch let error as SelectionCaptureError {
            log.info("selection.read stage=failure kind=\(error.diagnosticLabel)")
            throw error
        }
    }

    /// App-scoped focused element first, system-wide only as compatibility
    /// fallback. Both scopes are re-validated against the target PID.
    private func resolveFocusedElement(targetPID: pid_t) throws -> any AccessibilityElement {
        var appScopedError: SelectionCaptureError?

        do {
            if let element = try accessibility.focusedElement(appPID: targetPID) {
                log.debug("selection.read stage=focus scope=application result=ok role=\(roleLabel(of: element))")
                return element
            }
            log.debug("selection.read stage=focus scope=application result=empty")
        } catch let error as SelectionCaptureError {
            appScopedError = error
            log.info("selection.read stage=focus scope=application result=failed error=\(error.diagnosticLabel)")
        } catch {
            appScopedError = .accessibilityFailure(-1)
            log.info("selection.read stage=focus scope=application result=failed error=unknown")
        }

        do {
            if let element = try accessibility.focusedElementSystemWide() {
                log.info("selection.read stage=focus scope=systemWide result=ok role=\(roleLabel(of: element))")
                return element
            }
            log.debug("selection.read stage=focus scope=systemWide result=empty")
        } catch let error as SelectionCaptureError {
            log.info("selection.read stage=focus scope=systemWide result=failed error=\(error.diagnosticLabel)")
            if appScopedError == nil { appScopedError = error }
        } catch {
            if appScopedError == nil { appScopedError = .accessibilityFailure(-1) }
            log.info("selection.read stage=focus scope=systemWide result=failed error=unknown")
        }

        try ensureFocus(targetPID, stage: "focusResolution")
        if let appScopedError {
            throw appScopedError
        }
        throw SelectionCaptureError.noSelection
    }

    private func extractSelection(
        from element: any AccessibilityElement,
        targetPID: pid_t
    ) throws -> String {
        var sawSupportedAttribute = false
        var sawUnsupportedAttribute = false
        var pendingError: SelectionCaptureError?

        do {
            if let selected = try accessibility.selectedText(of: element) {
                sawSupportedAttribute = true
                if isUsable(selected) {
                    try ensureFocus(targetPID, stage: "selectedText")
                    log.debug("selection.read stage=selectedText result=ok length=\(selected.count)")
                    return selected
                }
                log.debug("selection.read stage=selectedText result=empty")
            } else {
                log.debug("selection.read stage=selectedText result=missing")
            }
        } catch let error as SelectionCaptureError {
            switch error {
            case .unsupportedApplication:
                sawUnsupportedAttribute = true
            case .permissionDenied, .focusChanged:
                throw error
            default:
                if pendingError == nil { pendingError = error }
            }
            log.debug("selection.read stage=selectedText result=failed error=\(error.diagnosticLabel)")
        } catch {
            if pendingError == nil { pendingError = .accessibilityFailure(-1) }
            log.debug("selection.read stage=selectedText result=failed error=unknown")
        }

        do {
            if let range = try accessibility.selectedTextRange(of: element) {
                sawSupportedAttribute = true
                log.debug("selection.read stage=selectedRange location=\(range.location) length=\(range.length)")
                if range.length > 0 {
                    if let value = try accessibility.value(of: element) {
                        sawSupportedAttribute = true
                        if let extracted = extract(range: range, from: value),
                           isUsable(extracted) {
                            try ensureFocus(targetPID, stage: "rangeValue")
                            log.debug("selection.read stage=rangeValue result=ok length=\(extracted.count)")
                            return extracted
                        }
                        log.debug("selection.read stage=rangeValue result=invalid")
                    } else {
                        log.debug("selection.read stage=value result=missing")
                    }
                }
            } else {
                log.debug("selection.read stage=selectedRange result=missing")
            }
        } catch let error as SelectionCaptureError {
            switch error {
            case .unsupportedApplication:
                sawUnsupportedAttribute = true
            case .permissionDenied, .focusChanged:
                throw error
            default:
                if pendingError == nil { pendingError = error }
            }
            log.debug("selection.read stage=rangeValue result=failed error=\(error.diagnosticLabel)")
        } catch {
            if pendingError == nil { pendingError = .accessibilityFailure(-1) }
            log.debug("selection.read stage=rangeValue result=failed error=unknown")
        }

        try ensureFocus(targetPID, stage: "conclusion")
        if let pendingError {
            throw pendingError
        }
        if sawUnsupportedAttribute && !sawSupportedAttribute {
            throw SelectionCaptureError.unsupportedApplication
        }
        throw SelectionCaptureError.noSelection
    }

    private func ensureFocus(_ pid: pid_t, stage: String) throws {
        guard frontmost.frontmostApplicationPID() == pid else {
            log.info("selection.read stage=focusCheck result=focusChanged scope=\(stage)")
            throw SelectionCaptureError.focusChanged
        }
    }

    private func roleLabel(of element: any AccessibilityElement) -> String {
        let role = (try? accessibility.role(of: element)) ?? nil
        return role ?? "unknown"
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
