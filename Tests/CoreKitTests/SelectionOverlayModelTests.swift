import CoreGraphics
import Testing
@testable import CoreKit

@Suite("Selection overlay model")
struct SelectionOverlayModelTests {
    private let screen1 = ScreenDescriptor(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 1000, height: 800),
        pixelWidth: 2000,
        pixelHeight: 1600
    )

    private let screen2 = ScreenDescriptor(
        id: 2,
        frame: CGRect(x: -800, y: 0, width: 800, height: 600),
        pixelWidth: 1600,
        pixelHeight: 1200
    )

    @Test("drag on the second display produces a pixel selection")
    func secondDisplay() throws {
        var model = SelectionOverlayModel(screens: [screen1, screen2])
        model.begin(at: CGPoint(x: -700, y: 100))
        model.update(to: CGPoint(x: -500, y: 200))
        let selection = model.finish()
        let result = try #require(selection)

        #expect(result.screen.id == 2)
        #expect(result.rect == CGRect(x: -700, y: 100, width: 200, height: 100))
        #expect(result.pixelRect == CGRect(x: 200, y: 200, width: 400, height: 200))
        #expect(model.state == .completed)
    }

    @Test("dragging outside the starting display is clamped")
    func clampsToActiveScreen() throws {
        var model = SelectionOverlayModel(screens: [screen1, screen2])
        model.begin(at: CGPoint(x: 900, y: 700))
        model.update(to: CGPoint(x: 2000, y: 2000))
        let selection = model.finish()
        let result = try #require(selection)

        #expect(result.rect == CGRect(x: 900, y: 700, width: 100, height: 100))
        #expect(result.pixelRect == CGRect(x: 1800, y: 1400, width: 200, height: 200))
    }

    @Test("escape cancels and clears the in-progress selection")
    func cancel() {
        var model = SelectionOverlayModel(screens: [screen1])
        model.begin(at: CGPoint(x: 100, y: 100))
        model.update(to: CGPoint(x: 200, y: 200))
        model.cancel()

        #expect(model.state == .cancelled)
        #expect(model.selectionRect == nil)
        #expect(model.finish() == nil)
    }

    @Test("a click without drag is rejected")
    func clickWithoutDrag() {
        var model = SelectionOverlayModel(screens: [screen1])
        model.begin(at: CGPoint(x: 100, y: 100))
        model.update(to: CGPoint(x: 100, y: 100))

        #expect(model.finish() == nil)
        #expect(model.state == .cancelled)
    }

    @Test("starting outside every display stays idle")
    func outsideScreens() {
        var model = SelectionOverlayModel(screens: [screen1])
        model.begin(at: CGPoint(x: 5000, y: 5000))

        #expect(model.state == .idle)
        #expect(model.activeScreen == nil)
    }
}
