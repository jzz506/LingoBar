import Foundation
import Testing
@testable import CoreKit

@MainActor
private final class MockAXElement: AccessibilityElement {}

@MainActor
private final class MockAccessibility: AccessibilitySelecting {
    var trusted = true
    var pids: [pid_t?] = [42]
    private var pidIndex = 0

    var focusedElementCallCount = 0
    var selectedTextCallCount = 0
    var selectedRangeCallCount = 0
    var valueCallCount = 0

    var focusedElementError: SelectionCaptureError?
    var focusedElementValue: (any AccessibilityElement)? = MockAXElement()
    var selectedTextError: SelectionCaptureError?
    var selectedRangeError: SelectionCaptureError?
    var valueError: SelectionCaptureError?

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

    func focusedElement() throws -> (any AccessibilityElement)? {
        focusedElementCallCount += 1
        if let focusedElementError {
            throw focusedElementError
        }
        return focusedElementValue
    }

    func selectedText(of element: any AccessibilityElement) throws -> String? {
        selectedTextCallCount += 1
        if let selectedTextError {
            throw selectedTextError
        }
        return selectedTextValue
    }

    func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange? {
        selectedRangeCallCount += 1
        if let selectedRangeError {
            throw selectedRangeError
        }
        return selectedRangeValue
    }

    func value(of element: any AccessibilityElement) throws -> String? {
        valueCallCount += 1
        if let valueError {
            throw valueError
        }
        return valueValue
    }
}

@Test @MainActor
func selectionReaderReturnsSelectedText() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = "hello\nworld"
    let reader = SelectionReader(accessibility: ax)

    #expect(try reader.readSelection() == "hello\nworld")
    #expect(ax.focusedElementCallCount == 1)
    #expect(ax.selectedTextCallCount == 1)
    #expect(ax.selectedRangeCallCount == 0)
}

@Test @MainActor
func selectionReaderUsesRangeAndValueWhenSelectedTextIsUnavailable() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 2, length: 3)
    ax.valueValue = "abcdef"
    let reader = SelectionReader(accessibility: ax)

    #expect(try reader.readSelection() == "cde")
    #expect(ax.selectedRangeCallCount == 1)
    #expect(ax.valueCallCount == 1)
}

@Test @MainActor
func selectionReaderPreservesUnicodeAndLineBreaksFromRange() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 1, length: 4)
    ax.valueValue = "A😀B\nC"
    let reader = SelectionReader(accessibility: ax)

    #expect(try reader.readSelection() == "😀B\n")
}

@Test @MainActor
func selectionReaderRejectsEmptyAndWhitespaceOnlySelections() throws {
    for value in ["", "   ", "\n\t "] {
        let ax = MockAccessibility()
        ax.selectedTextValue = value
        ax.selectedRangeValue = nil
        let reader = SelectionReader(accessibility: ax)

        do {
            _ = try reader.readSelection()
            Issue.record("Expected noSelection")
        } catch let error as SelectionCaptureError {
            #expect(error == .noSelection)
        }
    }
}

@Test @MainActor
func selectionReaderRejectsInvalidRange() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 10, length: 5)
    ax.valueValue = "short"
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected noSelection")
    } catch let error as SelectionCaptureError {
        #expect(error == .noSelection)
    }
}

@Test @MainActor
func selectionReaderReportsPermissionDeniedWithoutTouchingAXElement() throws {
    let ax = MockAccessibility()
    ax.trusted = false
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected permissionDenied")
    } catch let error as SelectionCaptureError {
        #expect(error == .permissionDenied)
    }
    #expect(ax.focusedElementCallCount == 0)
}

@Test @MainActor
func selectionReaderReportsTimeout() throws {
    let ax = MockAccessibility()
    ax.focusedElementError = .timeout
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected timeout")
    } catch let error as SelectionCaptureError {
        #expect(error == .timeout)
    }
}

@Test @MainActor
func selectionReaderReportsFocusChangeBeforeSelection() throws {
    let ax = MockAccessibility()
    ax.pids = [42, 99]
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected focusChanged")
    } catch let error as SelectionCaptureError {
        #expect(error == .focusChanged)
    }
}

@Test @MainActor
func selectionReaderReportsFocusChangeAfterReadingText() throws {
    let ax = MockAccessibility()
    ax.pids = [42, 42, 99]
    ax.selectedTextValue = "text"
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected focusChanged")
    } catch let error as SelectionCaptureError {
        #expect(error == .focusChanged)
    }
}

@Test @MainActor
func selectionReaderRejectsRangeWithZeroLength() throws {
    let ax = MockAccessibility()
    ax.selectedTextValue = nil
    ax.selectedRangeValue = NSRange(location: 0, length: 0)
    ax.valueValue = "text"
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected noSelection")
    } catch let error as SelectionCaptureError {
        #expect(error == .noSelection)
    }
}

@Test @MainActor
func selectionReaderRechecksFocusWhenFocusedElementDisappears() throws {
    let ax = MockAccessibility()
    ax.focusedElementValue = nil
    ax.pids = [42, 42, 99]
    let reader = SelectionReader(accessibility: ax)

    do {
        _ = try reader.readSelection()
        Issue.record("Expected focusChanged")
    } catch let error as SelectionCaptureError {
        #expect(error == .focusChanged)
    }
}
