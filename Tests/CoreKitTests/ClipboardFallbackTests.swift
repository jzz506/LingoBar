import AppKit
import Foundation
import Testing
@testable import CoreKit

private func textItem(_ value: String) -> PasteboardItemSnapshot {
    PasteboardItemSnapshot(representations: [
        PasteboardRepresentation(
            type: NSPasteboard.PasteboardType.string.rawValue,
            data: Data(value.utf8)
        )
    ])
}

private let fastTiming = ClipboardFallbackTiming(
    changeTimeout: 0.02,
    pollInterval: 0.005
)

@MainActor
private func expectCaptureError(
    _ expected: SelectionCaptureError,
    operation: @MainActor () async throws -> String
) async {
    do {
        _ = try await operation()
        Issue.record("Expected \(expected)")
    } catch let error as SelectionCaptureError {
        #expect(error == expected)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@MainActor
private func makeFallback(
    policy: ClipboardFallbackPolicy,
    timing: ClipboardFallbackTiming = fastTiming
) -> (
    fallback: ClipboardFallback,
    ax: MockCaptureAccessibility,
    pasteboard: MockCapturePasteboard,
    secureInput: MockSecureInput,
    sender: MockCopySender
) {
    let ax = MockCaptureAccessibility()
    let pasteboard = MockCapturePasteboard()
    let secureInput = MockSecureInput()
    let sender = MockCopySender()
    let fallback = ClipboardFallback(
        accessibility: ax,
        snapshotter: PasteboardSnapshotter(pasteboard: pasteboard),
        secureInput: secureInput,
        copySender: sender,
        policy: policy,
        timing: timing
    )
    return (fallback, ax, pasteboard, secureInput, sender)
}

@Test @MainActor
func fallbackIsDisabledByDefaultAndNeverTouchesThePasteboard() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .disabled)

    await expectCaptureError(.clipboardFallbackDisabled) { try await fallback.captureSelection() }
    #expect(pasteboard.readItemsCallCount == 0)
    #expect(sender.sendCount == 0)
}

@Test @MainActor
func fallbackRequiresAccessibilityTrustWithoutPrompting() async {
    let (fallback, ax, pasteboard, _, sender) = makeFallback(policy: .enabled)
    ax.trusted = false

    await expectCaptureError(.permissionDenied) { try await fallback.captureSelection() }
    #expect(pasteboard.readItemsCallCount == 0)
    #expect(sender.sendCount == 0)
}

@Test @MainActor
func fallbackDoesNotPostCopyUnderSecureInput() async {
    let (fallback, _, pasteboard, secureInput, sender) = makeFallback(policy: .enabled)
    secureInput.enabled = true

    await expectCaptureError(.secureInput) { try await fallback.captureSelection() }
    #expect(pasteboard.readItemsCallCount == 0)
    #expect(sender.sendCount == 0)
}

@Test @MainActor
func fallbackCopiesAndRestoresTheOriginalClipboard() async throws {
    let (fallback, ax, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    pasteboard.items = [original]
    sender.onSend = {
        pasteboard.stringValue = "new"
        pasteboard.changeCount = 2
    }

    let result = try await fallback.captureSelection()

    #expect(result == "new")
    #expect(sender.sendCount == 1)
    #expect(pasteboard.restoreCallCount == 1)
    #expect(pasteboard.items == [original])
    #expect(pasteboard.changeCount == 3)
    #expect(ax.pids == [42])
}

@Test @MainActor
func fallbackTimesOutWithoutRestoringAnUntouchedClipboard() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    pasteboard.items = [original]

    await expectCaptureError(.timeout) { try await fallback.captureSelection() }
    #expect(sender.sendCount == 1)
    #expect(pasteboard.restoreCallCount == 0)
    #expect(pasteboard.items == [original])
}

@Test @MainActor
func fallbackRestoresBeforeReportingFocusChange() async {
    let (fallback, ax, pasteboard, _, sender) = makeFallback(policy: .enabled)
    ax.pids = [42, 42, 99]
    let original = textItem("old")
    pasteboard.items = [original]
    sender.onSend = {
        pasteboard.stringValue = "copied"
        pasteboard.changeCount = 2
    }

    await expectCaptureError(.focusChanged) { try await fallback.captureSelection() }
    #expect(pasteboard.restoreCallCount == 1)
    #expect(pasteboard.items == [original])
}

@Test @MainActor
func fallbackNeverOverwritesANewerUserCopy() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    let newer = textItem("user-new")
    pasteboard.items = [original]
    sender.onSend = {
        pasteboard.stringValue = "copied"
        pasteboard.changeCount = 2
    }
    pasteboard.onReadString = {
        pasteboard.items = [newer]
        pasteboard.changeCount = 3
    }

    await expectCaptureError(.concurrentClipboardModification) { try await fallback.captureSelection() }
    #expect(pasteboard.restoreCallCount == 0)
    #expect(pasteboard.items == [newer])
}

@Test @MainActor
func fallbackDoesNotRestoreAmbiguousNonTextClipboardContent() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    let image = PasteboardItemSnapshot(representations: [
        PasteboardRepresentation(type: "public.png", data: Data([0x89, 0x50, 0x4E, 0x47]))
    ])
    pasteboard.items = [original]
    sender.onSend = {
        pasteboard.stringValue = nil
        pasteboard.items = [image]
        pasteboard.changeCount = 2
    }

    await expectCaptureError(.clipboardReadFailed) { try await fallback.captureSelection() }
    #expect(pasteboard.restoreCallCount == 0)
    #expect(pasteboard.items == [image])
}

@Test @MainActor
func fallbackTreatsWhitespaceCopyAsNoSelectionAndRestores() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    pasteboard.items = [original]
    sender.onSend = {
        pasteboard.stringValue = "  \n "
        pasteboard.changeCount = 2
    }

    await expectCaptureError(.noSelection) { try await fallback.captureSelection() }
    #expect(pasteboard.restoreCallCount == 1)
    #expect(pasteboard.items == [original])
}

@Test @MainActor
func fallbackReportsCopyCommandFailureWithoutTouchingTheClipboard() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    pasteboard.items = [original]
    sender.error = SelectionCaptureError.copyCommandFailed

    await expectCaptureError(.copyCommandFailed) { try await fallback.captureSelection() }
    #expect(pasteboard.restoreCallCount == 0)
    #expect(pasteboard.items == [original])
}

@Test @MainActor
func fallbackAbortsWhenSnapshotIsIncomplete() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    pasteboard.items = [textItem("old")]
    pasteboard.readItemsError = .missingRepresentation(type: "public.rtf")

    await expectCaptureError(.clipboardSnapshotUnavailable) { try await fallback.captureSelection() }
    #expect(sender.sendCount == 0)
    #expect(pasteboard.restoreCallCount == 0)
    #expect(pasteboard.items == [textItem("old")])
}

@Test @MainActor
func fallbackCleansUpAPartiallyPostedCopyThatThrew() async {
    let (fallback, _, pasteboard, _, sender) = makeFallback(policy: .enabled)
    let original = textItem("old")
    pasteboard.items = [original]
    sender.onSend = {
        pasteboard.stringValue = "partial"
        pasteboard.changeCount = 2
    }
    sender.error = SelectionCaptureError.copyCommandFailed

    await expectCaptureError(.copyCommandFailed) {
        try await fallback.captureSelection()
    }
    #expect(pasteboard.restoreCallCount == 1)
    #expect(pasteboard.items == [original])
}
