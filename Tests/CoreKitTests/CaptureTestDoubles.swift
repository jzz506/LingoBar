import AppKit
import Foundation
@testable import CoreKit

@MainActor
final class MockCaptureElement: AccessibilityElement {}

@MainActor
final class MockCaptureAccessibility: AccessibilitySelecting {
    var trusted = true
    var pids: [pid_t?] = [42]
    private var pidIndex = 0

    var selectedTextValue: String?
    var selectedRangeValue: NSRange?
    var valueValue: String?

    func isTrusted() -> Bool {
        trusted
    }

    func frontmostApplicationPID() -> pid_t? {
        defer { pidIndex += 1 }
        if pids.isEmpty {
            return nil
        }
        return pids[min(pidIndex, pids.count - 1)]
    }

    var appScopedElement: (any AccessibilityElement)? = MockCaptureElement()
    var appScopedError: SelectionCaptureError?
    var systemWideElement: (any AccessibilityElement)?
    var systemWideError: SelectionCaptureError?

    func focusedElement(appPID pid: pid_t) throws -> (any AccessibilityElement)? {
        if let appScopedError { throw appScopedError }
        return appScopedElement
    }

    func focusedElementSystemWide() throws -> (any AccessibilityElement)? {
        if let systemWideError { throw systemWideError }
        return systemWideElement
    }

    func selectedText(of element: any AccessibilityElement) throws -> String? {
        selectedTextValue
    }

    func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange? {
        selectedRangeValue
    }

    func value(of element: any AccessibilityElement) throws -> String? {
        valueValue
    }
}

@MainActor
final class MockSecureInput: SecureInputProviding {
    var enabled = false

    func isSecureInputEnabled() -> Bool {
        enabled
    }
}

@MainActor
final class MockCopySender: CopyCommandSending {
    var sendCount = 0
    var error: Error?
    var onSend: (() -> Void)?

    func sendCopy() throws {
        sendCount += 1
        onSend?()
        if let error {
            throw error
        }
    }
}

@MainActor
final class MockCapturePasteboard: PasteboardAccess {
    var changeCount = 1
    var items: [PasteboardItemSnapshot] = []
    var stringValue: String?
    var readItemsError: PasteboardSnapshotError?
    var restoreError: PasteboardSnapshotError?

    var readItemsCallCount = 0
    var restoreCallCount = 0
    var readStringCallCount = 0

    var onReadItems: (() -> Void)?
    var onReadString: (() -> Void)?
    var onRestore: (() -> Void)?

    func readItems() throws -> [PasteboardItemSnapshot] {
        readItemsCallCount += 1
        onReadItems?()
        if let readItemsError {
            throw readItemsError
        }
        return items
    }

    func readString() -> String? {
        readStringCallCount += 1
        onReadString?()
        return stringValue
    }

    func restore(_ snapshot: PasteboardSnapshot) throws {
        restoreCallCount += 1
        onRestore?()
        if let restoreError {
            throw restoreError
        }
        items = snapshot.items
        changeCount += 1
        stringValue = snapshot.items
            .flatMap(\.representations)
            .first { $0.type == NSPasteboard.PasteboardType.string.rawValue }
            .flatMap { String(data: $0.data, encoding: .utf8) }
    }
}

func captureTextData(_ value: String) -> Data {
    Data(value.utf8)
}