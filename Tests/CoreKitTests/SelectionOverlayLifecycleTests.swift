import AppKit
import CoreGraphics
import CoreKit
import Testing
@testable import LingoBarApp

/// Collects the deferred release work so a test can run it by hand instead of
/// waiting for the main queue.
@MainActor
private final class ManualReleaseScheduler {
    private(set) var pending: [() -> Void] = []

    var pendingCount: Int { pending.count }

    func schedule(_ work: @escaping @MainActor () -> Void) {
        pending.append {
            MainActor.assumeIsolated { work() }
        }
    }

    func runAll() {
        let queued = pending
        pending.removeAll()
        for work in queued {
            work()
        }
    }
}

@MainActor
struct SelectionOverlayLifecycleTests {
    private func makeSelection() -> ScreenSelection {
        let screen = ScreenDescriptor(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            pixelWidth: 2_880,
            pixelHeight: 1_800
        )
        return ScreenSelection(
            screen: screen,
            rect: CGRect(x: 10, y: 20, width: 100, height: 50),
            pixelRect: CGRect(x: 20, y: 40, width: 200, height: 100)
        )
    }

    private func makeLifecycle(_ scheduler: ManualReleaseScheduler) -> SelectionOverlayLifecycle {
        SelectionOverlayLifecycle(scheduleRelease: { work in scheduler.schedule(work) })
    }

    @Test func beginAcceptsExactlyOneSession() async {
        let lifecycle = makeLifecycle(ManualReleaseScheduler())
        let first = lifecycle.begin { _ in }
        let second = lifecycle.begin { _ in }
        #expect(first)
        #expect(!second)
        #expect(lifecycle.isPresenting)
    }

    @Test func finishDeliversTheSelectionExactlyOnce() async {
        let lifecycle = makeLifecycle(ManualReleaseScheduler())
        var delivered: [ScreenSelection?] = []
        let started = lifecycle.begin { delivered.append($0) }

        let selection = makeSelection()
        var orderOutCount = 0
        var released = 0
        let finished = lifecycle.finish(
            with: selection,
            orderOut: { orderOutCount += 1 },
            release: { released += 1 }
        )
        let firstDelivery = delivered
        let firstOrderOut = orderOutCount

        // A stale mouse-up or a shutdown during capture must not resume twice.
        let finishedAgain = lifecycle.finish(
            with: nil,
            orderOut: { orderOutCount += 1 },
            release: { released += 1 }
        )
        let secondDelivery = delivered
        let secondOrderOut = orderOutCount
        let pending = lifecycle.isPresenting

        #expect(started)
        #expect(finished)
        #expect(firstDelivery == [selection])
        #expect(firstOrderOut == 1)
        #expect(!finishedAgain)
        #expect(secondDelivery.count == 1)
        #expect(secondOrderOut == 1)
        #expect(!pending)
    }

    @Test func cancelUsesTheSameTeardownPath() async {
        let lifecycle = makeLifecycle(ManualReleaseScheduler())
        var delivered: [ScreenSelection?] = []
        var orderOutCount = 0
        let started = lifecycle.begin { delivered.append($0) }
        let cancelled = lifecycle.finish(
            with: nil,
            orderOut: { orderOutCount += 1 },
            release: {}
        )
        let cancelledAgain = lifecycle.finish(
            with: nil,
            orderOut: { orderOutCount += 1 },
            release: {}
        )
        let deliveredNow = delivered
        let orderOutNow = orderOutCount

        #expect(started)
        #expect(cancelled)
        #expect(!cancelledAgain)
        #expect(deliveredNow == [nil])
        #expect(orderOutNow == 1)
    }

    @Test func windowsAreOrderedOutBeforeTheCompletionIsDelivered() async {
        let lifecycle = makeLifecycle(ManualReleaseScheduler())
        var events: [String] = []
        _ = lifecycle.begin { _ in events.append("completion") }
        _ = lifecycle.finish(
            with: nil,
            orderOut: { events.append("orderOut") },
            release: { events.append("release") }
        )
        let recorded = events
        #expect(recorded == ["orderOut", "completion"])
    }

    @Test func releaseIsDeferredToTheNextMainQueuePass() async {
        let scheduler = ManualReleaseScheduler()
        let lifecycle = makeLifecycle(scheduler)
        var events: [String] = []
        _ = lifecycle.begin { _ in }
        _ = lifecycle.finish(
            with: nil,
            orderOut: { events.append("orderOut") },
            release: { events.append("release") }
        )
        let beforeRelease = events
        let pendingBefore = scheduler.pendingCount

        scheduler.runAll()
        let afterRelease = events
        let pendingAfter = scheduler.pendingCount

        #expect(beforeRelease == ["orderOut"])
        #expect(pendingBefore == 1)
        #expect(afterRelease == ["orderOut", "release"])
        #expect(pendingAfter == 0)
    }

    @Test func finishWithoutASessionIsIgnored() async {
        let scheduler = ManualReleaseScheduler()
        let lifecycle = makeLifecycle(scheduler)
        var events: [String] = []
        let finished = lifecycle.finish(
            with: nil,
            orderOut: { events.append("orderOut") },
            release: { events.append("release") }
        )
        let recorded = events
        let pending = scheduler.pendingCount
        let releases = lifecycle.scheduledReleaseCount

        #expect(!finished)
        #expect(recorded.isEmpty)
        #expect(pending == 0)
        #expect(releases == 0)
    }

    @Test func aNewSessionCanStartAfterTheReleaseRan() async {
        let scheduler = ManualReleaseScheduler()
        let lifecycle = makeLifecycle(scheduler)
        var first: [ScreenSelection?] = []
        var second: [ScreenSelection?] = []
        _ = lifecycle.begin { first.append($0) }
        _ = lifecycle.finish(with: nil, orderOut: {}, release: {})
        scheduler.runAll()

        let restarted = lifecycle.begin { second.append($0) }
        let selection = makeSelection()
        _ = lifecycle.finish(with: selection, orderOut: {}, release: {})
        let firstResult = first
        let secondResult = second

        #expect(restarted)
        #expect(firstResult == [nil])
        #expect(secondResult == [selection])
        #expect(lifecycle.scheduledReleaseCount == 2)
    }

    @Test func cancellingAnIdleOverlayDoesNothing() async {
        let scheduler = ManualReleaseScheduler()
        let overlay = AppKitSelectionOverlay(lifecycle: makeLifecycle(scheduler))
        overlay.cancelSelection()
        overlay.cancelSelection()
        #expect(scheduler.pendingCount == 0)
    }
}
