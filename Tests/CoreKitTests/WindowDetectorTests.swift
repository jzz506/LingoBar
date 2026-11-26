import CoreGraphics
import Foundation
import Testing
@testable import CoreKit

@Suite("Window detector")
struct WindowDetectorTests {
    private func window(_ id: UInt32, _ rect: CGRect, layer: Int = 0, onScreen: Bool = true, owner: String? = "app") -> ShareableWindow {
        ShareableWindow(id: id, frame: rect, layer: layer, isOnScreen: onScreen, ownerBundleID: owner)
    }

    @Test("Smallest top-level on-screen window wins")
    func smallestWins() {
        let windows = [
            window(1, CGRect(x: 0, y: 0, width: 500, height: 400)),
            window(2, CGRect(x: 10, y: 10, width: 100, height: 100))
        ]
        #expect(WindowDetector.window(at: CGPoint(x: 20, y: 20), in: windows)?.id == 2)
    }

    @Test("Non-zero layers, off-screen and empty windows are ignored")
    func filters() {
        let windows = [
            window(1, CGRect(x: 0, y: 0, width: 100, height: 100), layer: 1),
            window(2, CGRect(x: 0, y: 0, width: 100, height: 100), onScreen: false),
            window(3, .zero),
            window(4, CGRect(x: 0, y: 0, width: 100, height: 100))
        ]
        #expect(WindowDetector.window(at: CGPoint(x: 10, y: 10), in: windows)?.id == 4)
    }

    @Test("Own bundle can be excluded")
    func excludesOwner() {
        let windows = [window(1, CGRect(x: 0, y: 0, width: 100, height: 100), owner: "com.lingobar.LingoBar")]
        #expect(WindowDetector.window(at: CGPoint(x: 10, y: 10), in: windows, excludingOwnerBundleID: "com.lingobar.LingoBar") == nil)
        #expect(WindowDetector.window(at: CGPoint(x: 10, y: 10), in: windows, excludingOwnerBundleID: "other")?.id == 1)
    }

    @Test("Equal areas fall back to stable id order")
    func equalAreaTieBreak() {
        let windows = [
            window(9, CGRect(x: 0, y: 0, width: 100, height: 100)),
            window(3, CGRect(x: 0, y: 0, width: 100, height: 100))
        ]
        #expect(WindowDetector.window(at: CGPoint(x: 10, y: 10), in: windows)?.id == 3)
    }
}
