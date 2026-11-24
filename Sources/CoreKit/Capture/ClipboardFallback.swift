import AppKit
import Carbon
import CoreGraphics
import Foundation

// MARK: - Policy and timing

public struct ClipboardFallbackPolicy: Equatable, Sendable {
    public let isEnabled: Bool

    public init(isEnabled: Bool = false) {
        self.isEnabled = isEnabled
    }

    public static let disabled = ClipboardFallbackPolicy()
    public static let enabled = ClipboardFallbackPolicy(isEnabled: true)
}

public struct ClipboardFallbackTiming: Equatable, Sendable {
    /// The documented fallback budget. Callers must not extend it silently.
    public let changeTimeout: TimeInterval
    public let pollInterval: TimeInterval

    public init(
        changeTimeout: TimeInterval = 0.15,
        pollInterval: TimeInterval = 0.01
    ) {
        precondition(changeTimeout > 0)
        precondition(pollInterval > 0)
        self.changeTimeout = changeTimeout
        self.pollInterval = pollInterval
    }

    public static let standard = ClipboardFallbackTiming()
}

// MARK: - Injection seams

@MainActor
public protocol SecureInputProviding: AnyObject {
    func isSecureInputEnabled() -> Bool
}

@MainActor
public final class SystemSecureInput: SecureInputProviding {
    public init() {}

    public func isSecureInputEnabled() -> Bool {
        IsSecureEventInputEnabled()
    }
}

@MainActor
public protocol CopyCommandSending: AnyObject {
    func sendCopy() throws
}

/// Production Command+C sender. It is compiled but must not be invoked without
/// explicit user approval and an enabled fallback policy.
@MainActor
public final class CGEventCopyCommandSender: CopyCommandSending {
    public init() {}

    public func sendCopy() throws {
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(
                  keyboardEventSource: source,
                  virtualKey: 0x08,
                  keyDown: true
              ),
              let up = CGEvent(
                  keyboardEventSource: source,
                  virtualKey: 0x08,
                  keyDown: false
              ) else {
            throw SelectionCaptureError.copyCommandFailed
        }

        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}

// MARK: - Fallback lifecycle

/// Opt-in clipboard fallback. It is disabled by default and never touches the
/// pasteboard unless the caller supplies an enabled policy.
///
/// Restoration is best-effort, not an atomic clipboard transaction. External
/// writers can race the final write even after a changeCount check.
@MainActor
public final class ClipboardFallback {
    private let accessibility: AccessibilitySelecting
    private let snapshotter: PasteboardSnapshotter
    private let secureInput: SecureInputProviding
    private let copySender: CopyCommandSending
    private let policy: ClipboardFallbackPolicy
    private let timing: ClipboardFallbackTiming

    public init(
        accessibility: AccessibilitySelecting,
        snapshotter: PasteboardSnapshotter,
        secureInput: SecureInputProviding,
        copySender: CopyCommandSending,
        policy: ClipboardFallbackPolicy = .disabled,
        timing: ClipboardFallbackTiming = .standard
    ) {
        self.accessibility = accessibility
        self.snapshotter = snapshotter
        self.secureInput = secureInput
        self.copySender = copySender
        self.policy = policy
        self.timing = timing
    }

    public var isEnabled: Bool {
        policy.isEnabled
    }

    public func captureSelection() async throws -> String {
        guard policy.isEnabled else {
            throw SelectionCaptureError.clipboardFallbackDisabled
        }
        guard accessibility.isTrusted() else {
            throw SelectionCaptureError.permissionDenied
        }
        guard !secureInput.isSecureInputEnabled() else {
            throw SelectionCaptureError.secureInput
        }
        guard let targetPID = accessibility.frontmostApplicationPID() else {
            throw SelectionCaptureError.focusChanged
        }

        let snapshot: PasteboardSnapshot
        do {
            snapshot = try snapshotter.capture()
        } catch let error as PasteboardSnapshotError {
            switch error {
            case .concurrentModification:
                throw SelectionCaptureError.concurrentClipboardModification
            default:
                throw SelectionCaptureError.clipboardSnapshotUnavailable
            }
        } catch {
            throw SelectionCaptureError.clipboardSnapshotUnavailable
        }

        // Recheck focus and ownership after the snapshot and immediately before
        // posting a real copy event.
        guard accessibility.frontmostApplicationPID() == targetPID else {
            throw SelectionCaptureError.focusChanged
        }
        guard snapshotter.currentChangeCount == snapshot.changeCount else {
            throw SelectionCaptureError.concurrentClipboardModification
        }

        do {
            try copySender.sendCopy()
        } catch {
            // A partially posted event may still have changed the clipboard.
            // Restore only when no newer write arrived; otherwise leave it alone.
            if snapshotter.currentChangeCount != snapshot.changeCount {
                try? restoreIfOwned(
                    snapshot,
                    expectedChangeCount: snapshotter.currentChangeCount
                )
            }
            throw SelectionCaptureError.copyCommandFailed
        }

        let copiedChange: Int
        do {
            copiedChange = try await waitForClipboardChange(after: snapshot.changeCount)
        } catch is CancellationError {
            if snapshotter.currentChangeCount != snapshot.changeCount {
                try? restoreIfOwned(snapshot, expectedChangeCount: snapshotter.currentChangeCount)
            }
            throw CancellationError()
        }

        guard let copiedText = snapshotter.readString() else {
            // No text means either the copy produced nothing or another writer
            // replaced the pasteboard with a non-text representation. Without
            // positive evidence that the content belongs to our copy, restoring
            // could destroy a newer user clipboard write, so leave it untouched.
            throw SelectionCaptureError.clipboardReadFailed
        }

        guard !copiedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            try restoreIfOwned(snapshot, expectedChangeCount: copiedChange)
            throw SelectionCaptureError.noSelection
        }

        guard accessibility.frontmostApplicationPID() == targetPID else {
            try restoreIfOwned(snapshot, expectedChangeCount: copiedChange)
            throw SelectionCaptureError.focusChanged
        }

        try restoreIfOwned(snapshot, expectedChangeCount: copiedChange)
        return copiedText
    }

    private func waitForClipboardChange(after baseline: Int) async throws -> Int {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(timing.changeTimeout)

        while clock.now < deadline {
            if snapshotter.currentChangeCount != baseline {
                return snapshotter.currentChangeCount
            }
            try await Task.sleep(for: .seconds(timing.pollInterval))
        }
        // Final check closes the window between the last poll and the deadline.
        if snapshotter.currentChangeCount != baseline {
            return snapshotter.currentChangeCount
        }
        throw SelectionCaptureError.timeout
    }

    /// Restores only when the clipboard still belongs to our copy. If the user
    /// copied something newer, this throws and leaves that newer content intact.
    private func restoreIfOwned(
        _ snapshot: PasteboardSnapshot,
        expectedChangeCount: Int
    ) throws {
        guard snapshotter.currentChangeCount == expectedChangeCount else {
            throw SelectionCaptureError.concurrentClipboardModification
        }
        do {
            try snapshotter.restore(snapshot, expectedChangeCount: expectedChangeCount)
        } catch {
            throw SelectionCaptureError.clipboardRestoreFailed
        }
    }
}