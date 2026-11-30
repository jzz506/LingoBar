import Foundation
import Testing
@testable import CoreKit

@MainActor
private final class StubFrontmostSource: FrontmostApplicationProviding {
    var pid: pid_t?

    init(pid: pid_t?) {
        self.pid = pid
    }

    func frontmostApplicationPID() -> pid_t? { pid }
}

@MainActor
private func makeTracker(source: StubFrontmostSource) -> FrontmostApplicationTracker {
    FrontmostApplicationTracker(
        source: source,
        ownProcessIdentifier: 7,
        observesActivationNotifications: false
    )
}

@Test @MainActor
func trackerRemembersLastExternalApplicationWhileSelfIsFrontmost() {
    let source = StubFrontmostSource(pid: 42)
    let tracker = makeTracker(source: source)

    #expect(tracker.frontmostApplicationPID() == 42)

    source.pid = 7
    #expect(tracker.frontmostApplicationPID() == 42)
    #expect(tracker.lastExternalPID == 42)
}

@Test @MainActor
func trackerIgnoresOwnProcessActivation() {
    let source = StubFrontmostSource(pid: 7)
    let tracker = makeTracker(source: source)

    #expect(tracker.frontmostApplicationPID() == nil)

    tracker.record(7)
    #expect(tracker.lastExternalPID == nil)

    tracker.record(99)
    #expect(tracker.lastExternalPID == 99)

    source.pid = 7
    #expect(tracker.frontmostApplicationPID() == 99)
}
