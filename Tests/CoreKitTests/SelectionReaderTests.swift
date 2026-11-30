import Foundation
import Testing
@testable import CoreKit

private final class MockAXElement: AccessibilityElement {
    var processIdentifier: pid_t?
}

@MainActor
private final class ScriptedFrontmost: FrontmostApplicationProviding {
    private var pids: [pid_t?]
    private var index = 0
    private(set) var callCount = 0

    init(_ pids: [pid_t?]) {
        self.pids = pids
    }

    func frontmostApplicationPID() -> pid_t? {
        callCount += 1
        let value = pids[min(index, pids.count - 1)]
        if index < pids.count - 1 { index += 1 }
        return value
    }
}

@MainActor
private final class MockAccessibility: AccessibilitySelecting {
    var trusted = true
    var livePID: pid_t? = 42

    var appScopedCallCount = 0
    var systemWideCallCount = 0
    var selectedTextCallCount = 0
    var selectedRangeCallCount = 0
    var valueCallCount = 0

    var appScopedElement: (any AccessibilityElement)? = MockAXElement()
    var appScopedError: SelectionCaptureError?
    var systemWideElement: (any AccessibilityElement)?
    var systemWideError: SelectionCaptureError?

    var selectedTextValue: String?
    var selectedTextError: SelectionCaptureError?
    var selectedRangeValue: NSRange?
    var selectedRangeError: SelectionCaptureError?
    var valueValue: String?
    var valueError: SelectionCaptureError?
    var roleValue: String? = "AXTextArea"

    func isTrusted() -> Bool {
        trusted
    }

    func frontmostApplicationPID() -> pid_t? {
        livePID
    }

    func focusedElement(appPID pid: pid_t) throws -> (any AccessibilityElement)? {
        appScopedCallCount += 1
        if let appScopedError { throw appScopedError }
        return appScopedElement
    }

    func focusedElementSystemWide() throws -> (any AccessibilityElement)? {
        systemWideCallCount += 1
        if let systemWideError { throw systemWideError }
        return systemWideElement
    }

    func role(of element: any AccessibilityElement) throws -> String? {
        roleValue
    }

    func selectedText(of element: any AccessibilityElement) throws -> String? {
        selectedTextCallCount += 1
        if let selectedTextError { throw selectedTextError }
        return selectedTextValue
    }

    func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange? {
        selectedRangeCallCount += 1
        if let selectedRangeError { throw selectedRangeError }
        return selectedRangeValue
    }

    func value(of element: any AccessibilityElement) throws -> String? {
        valueCallCount += 1
        if let valueError { throw valueError }
        return valueValue
    }
}

@MainActor
private func makeReader(
    ax: MockAccessibility,
    pids: [pid_t?] = [42],
    buffer: LogBuffer? = nil
) -> SelectionReader {
    var log = Log(category: "selection")
    if let buffer {
        log = Log(category: "selection", buffer: buffer)
    }
    return SelectionReader(
        accessibility: ax,
        frontmost: ScriptedFrontmost(pids),
        log: log
    )
}

@MainActor
private func captureError(_ body: () throws -> String) -> SelectionCaptureError? {
    do {
        _ = try body()
        return nil
    } catch let error as SelectionCaptureError {
        return error
    } catch {
        Issue.record("unexpected error: \(error)")
        return nil
    }
}

// MARK: - Primary path

@Test @MainActor
func selectionReaderReturnsSelectedText() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = "hello\nworld"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "hello\nworld")
    #expect(ax.appScopedCallCount == 1)
    #expect(ax.systemWideCallCount == 0)
    #expect(ax.selectedTextCallCount == 1)
    #expect(ax.selectedRangeCallCount == 0)
}

@Test @MainActor
func selectionReaderUsesRangeAndValueWhenSelectedTextIsUnavailable() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 2, length: 3)
    ax.valueValue = "0123456"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "234")
    #expect(ax.selectedRangeCallCount == 1)
    #expect(ax.valueCallCount == 1)
}

@Test @MainActor
func selectionReaderPreservesUnicodeAndLineBreaksFromRange() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 1, length: 4)
    ax.valueValue = "A😀B\nC"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "😀B\n")
}

@Test @MainActor
func selectionReaderRejectsEmptyAndWhitespaceOnlySelections() throws {
    for value in ["", "   ", "\n\t"] {
        let ax = MockAccessibility()
        ax.selectedTextValue = value
        let reader = makeReader(ax: ax)

        let error = captureError { try reader.readSelection() }
        #expect(error == .noSelection)
    }
}

@Test @MainActor
func selectionReaderRejectsInvalidRange() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 10, length: 5)
    ax.valueValue = "short"
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .noSelection)
}

@Test @MainActor
func selectionReaderRejectsRangeWithZeroLength() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 0, length: 0)
    ax.valueValue = "unused"
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .noSelection)
    #expect(ax.valueCallCount == 0)
}

// MARK: - Permissions and focus

@Test @MainActor
func selectionReaderReportsPermissionDeniedWithoutTouchingAXElement() throws {
    let ax = MockAccessibility()
    ax.trusted = false
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .permissionDenied)
    #expect(ax.appScopedCallCount == 0)
    #expect(ax.systemWideCallCount == 0)
}

@Test @MainActor
func selectionReaderReportsFocusChangeBeforeSelection() throws {
    let ax = MockAccessibility()
    ax.appScopedElement = nil
    ax.selectedTextValue = "abc"
    let reader = makeReader(ax: ax, pids: [42, 99])

    let error = captureError { try reader.readSelection() }
    #expect(error == .focusChanged)
    #expect(ax.selectedTextCallCount == 0)
}

@Test @MainActor
func selectionReaderReportsFocusChangeAfterReadingText() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = "abc"
    let reader = makeReader(ax: ax, pids: [42, 99])

    let error = captureError { try reader.readSelection() }
    #expect(error == .focusChanged)
}

@Test @MainActor
func selectionReaderRechecksFocusWhenFocusedElementDisappears() throws {
    let ax = MockAccessibility()
    ax.appScopedElement = nil
    ax.systemWideElement = nil
    let reader = makeReader(ax: ax, pids: [42, 99])

    let error = captureError { try reader.readSelection() }
    #expect(error == .focusChanged)
}

// MARK: - App-scoped first, system-wide fallback

@Test @MainActor
func selectionReaderPrefersAppScopedElementOverSystemWide() throws {
    let ax = MockAccessibility()
    ax.systemWideElement = MockAXElement()
    ax.selectedTextValue = "scoped"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "scoped")
    #expect(ax.appScopedCallCount == 1)
    #expect(ax.systemWideCallCount == 0)
}

@Test @MainActor
func selectionReaderFallsBackToSystemWideWhenAppScopedIsEmpty() throws {
    let ax = MockAccessibility()
    ax.appScopedElement = nil
    ax.systemWideElement = MockAXElement()
    ax.selectedTextValue = "fallback"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "fallback")
    #expect(ax.appScopedCallCount == 1)
    #expect(ax.systemWideCallCount == 1)
}

@Test @MainActor
func selectionReaderFallsBackToSystemWideWhenAppScopedFails() throws {
    let ax = MockAccessibility()
    ax.appScopedError = .timeout
    ax.systemWideElement = MockAXElement()
    ax.selectedTextValue = "recovered"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "recovered")
    #expect(ax.systemWideCallCount == 1)
}

@Test @MainActor
func selectionReaderReportsTimeoutWhenBothScopesTimeOut() throws {
    let ax = MockAccessibility()
    ax.appScopedError = .timeout
    ax.systemWideError = .timeout
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .timeout)
}

// MARK: - Typed attribute failures

@Test @MainActor
func selectionReaderReportsTimeoutWhenSelectedTextTimesOut() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedTextError = .timeout
    ax.selectedRangeValue = nil
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .timeout)
}

@Test @MainActor
func selectionReaderReportsUnsupportedApplicationWhenNoTextAttributeExists() throws {
    let ax = MockAccessibility()
    ax.selectedTextError = .unsupportedApplication
    ax.selectedRangeError = .unsupportedApplication
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .unsupportedApplication)
    #expect(ax.valueCallCount == 0)
}

@Test @MainActor
func selectionReaderUsesRangeWhenSelectedTextAttributeIsUnsupported() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedTextError = .unsupportedApplication
    ax.selectedRangeValue = NSRange(location: 0, length: 5)
    ax.valueValue = "range text"
    let reader = makeReader(ax: ax)

    #expect(try reader.readSelection() == "range")
}

@Test @MainActor
func selectionReaderReportsFocusChangedWhenAttributeInvalidatesElement() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedTextError = .focusChanged
    let reader = makeReader(ax: ax)

    let error = captureError { try reader.readSelection() }
    #expect(error == .focusChanged)
    #expect(ax.selectedRangeCallCount == 0)
}

// MARK: - Diagnostics

@Test @MainActor
func selectionReaderDiagnosticsNeverLogSelectedText() throws {
    let buffer = LogBuffer(capacity: 50)
    let ax = MockAccessibility()
    ax.selectedTextValue = "ConfidentialPayload42"
    let reader = makeReader(ax: ax, buffer: buffer)

    #expect(try reader.readSelection() == "ConfidentialPayload42")

    let messages = buffer.allEntries().map(\.message)
    #expect(!messages.isEmpty)
    #expect(!messages.contains { $0.contains("ConfidentialPayload42") })
    #expect(messages.contains { $0.contains("stage=") })
    #expect(messages.contains { $0.contains("length=21") })
}

@Test @MainActor
func selectionReaderDiagnosticsRecordAxisErrorWithoutText() throws {
    let buffer = LogBuffer(capacity: 50)
    let ax = MockAccessibility()
    ax.selectedTextError = .unsupportedApplication
    ax.selectedRangeError = .unsupportedApplication
    let reader = makeReader(ax: ax, buffer: buffer)

    _ = captureError { try reader.readSelection() }

    let messages = buffer.allEntries().map(\.message)
    #expect(messages.contains { $0.contains("error=unsupportedApplication") })
    #expect(messages.contains { $0.contains("kind=unsupportedApplication") })
    #expect(!messages.contains { $0.contains("AXSelectedText") })
}
