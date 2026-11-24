import CoreGraphics
import Testing
@testable import CoreKit

@Suite("Window detector")
struct WindowDetectorTests {
    private let windows = [
        ShareableWindow(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
            layer: 0,
            isOnScreen: true,
            title: "Document",
            ownerBundleID: "com.example.app"
        ),
        ShareableWindow(
            id: 2,
            frame: CGRect(x: 100, y: 100, width: 300, height: 200),
            layer: 0,
            isOnScreen: true,
            title: "Inspector",
            ownerBundleID: "com.example.app"
        ),
        ShareableWindow(
            id: 3,
            frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
            layer: 1,
            isOnScreen: true,
            ownerBundleID: "com.example.app"
        ),
        ShareableWindow(
            id: 4,
            frame: CGRect(x: 0, y: 0, width: 1200, height: 800),
            layer: 0,
            isOnScreen: false,
            ownerBundleID: "com.example.app"
        )
    ]

    @Test("smallest on-screen layer-zero window wins")
    func smallestWindow() {
        let window = WindowDetector.window(
            at: CGPoint(x: 150, y: 150),
            in: windows
        )
        #expect(window?.id == 2)
    }

    @Test("owner exclusion is honored")
    func excludesOwner() {
        let window = WindowDetector.window(
            at: CGPoint(x: 150, y: 150),
            in: windows,
            excludingOwnerBundleID: "com.example.app"
        )
        #expect(window == nil)
    }

    @Test("off-screen, non-zero layer and out-of-frame windows are ignored")
    func filters() {
        #expect(WindowDetector.window(
            at: CGPoint(x: 1300, y: 900),
            in: windows
        ) == nil)
        #expect(WindowDetector.window(
            at: CGPoint(x: 10, y: 10),
            in: windows
        )?.id == 1)
    }
}
