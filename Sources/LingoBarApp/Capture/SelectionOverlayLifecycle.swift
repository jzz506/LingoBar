import CoreGraphics
import CoreKit

/// Single-shot teardown bookkeeping for the screenshot overlay.
///
/// The overlay finishes inside the mouse-up handler of one of its own windows.
/// Closing that window there released it while AppKit was still unwinding the
/// event, which crashed the process (EXC_BAD_ACCESS in objc_release). This type
/// owns the completion so it can only be delivered once, orders the windows out
/// synchronously, and defers their release to a later main-queue pass.
@MainActor
final class SelectionOverlayLifecycle {
    typealias Completion = (ScreenSelection?) -> Void

    /// Whether a selection session currently owns the completion.
    private(set) var isPresenting = false
    /// Number of scheduled releases; every session schedules at most one.
    private(set) var scheduledReleaseCount = 0

    private var pendingCompletion: Completion?
    private let scheduleRelease: @MainActor (@escaping @MainActor () -> Void) -> Void

    init(
        scheduleRelease: @escaping @MainActor (@escaping @MainActor () -> Void) -> Void
            = { work in SelectionOverlayLifecycle.scheduleOnMainQueue(work) }
    ) {
        self.scheduleRelease = scheduleRelease
    }

    /// Takes ownership of the completion. Returns false when a session is live,
    /// so a second request can never resume the first caller's continuation.
    func begin(_ completion: @escaping Completion) -> Bool {
        guard !isPresenting, pendingCompletion == nil else { return false }
        isPresenting = true
        pendingCompletion = completion
        return true
    }

    /// Ends the session exactly once.
    ///
    /// orderOut runs before the completion so the screen is clear when the
    /// caller starts capturing; release runs on a later main-queue pass so the
    /// windows outlive the event that closed them.
    @discardableResult
    func finish(
        with selection: ScreenSelection?,
        orderOut: () -> Void,
        release: @escaping @MainActor () -> Void
    ) -> Bool {
        guard let completion = pendingCompletion else { return false }
        pendingCompletion = nil
        isPresenting = false
        orderOut()
        scheduledReleaseCount += 1
        scheduleRelease(release)
        completion(selection)
        return true
    }

    nonisolated static func scheduleOnMainQueue(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                work()
            }
        }
    }
}
