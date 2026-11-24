import CoreGraphics
import Testing
@testable import CoreKit

@Suite("Screen coordinate mapper")
struct ScreenCoordinateMapperTests {
    private let retina = ScreenDescriptor(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        pixelWidth: 2880,
        pixelHeight: 1800
    )

    private let negative = ScreenDescriptor(
        id: 2,
        frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
        pixelWidth: 1920,
        pixelHeight: 1080
    )

    @Test("retina point selections become pixel rectangles")
    func retinaSelection() {
        let rect = ScreenCoordinateMapper.pixelRect(
            for: CGRect(x: 100, y: 200, width: 300, height: 100),
            on: retina
        )
        #expect(rect == CGRect(x: 200, y: 400, width: 600, height: 200))
    }

    @Test("negative-origin displays use their global origin")
    func negativeOrigin() {
        let rect = ScreenCoordinateMapper.pixelRect(
            for: CGRect(x: -1820, y: 100, width: 200, height: 50),
            on: negative
        )
        #expect(rect == CGRect(x: 100, y: 100, width: 200, height: 50))
    }

    @Test("selection is clamped to the display")
    func clamp() {
        let rect = ScreenCoordinateMapper.pixelRect(
            for: CGRect(x: -100, y: -50, width: 300, height: 200),
            on: retina
        )
        #expect(rect == CGRect(x: 0, y: 0, width: 400, height: 300))
    }

    @Test("empty and off-screen selections are rejected")
    func rejectsInvalid() {
        #expect(ScreenCoordinateMapper.pixelRect(
            for: CGRect(x: 10, y: 10, width: 0, height: 10),
            on: retina
        ) == nil)
        #expect(ScreenCoordinateMapper.pixelRect(
            for: CGRect(x: 5000, y: 10, width: 10, height: 10),
            on: retina
        ) == nil)
    }

    @Test("pixel rectangles round-trip to global points")
    func roundTrip() throws {
        let global = CGRect(x: 120, y: 240, width: 300, height: 100)
        let pixels = try #require(ScreenCoordinateMapper.pixelRect(for: global, on: retina))
        let back = try #require(ScreenCoordinateMapper.globalRect(forPixelRect: pixels, on: retina))
        #expect(back == global)
    }

    @Test("screen lookup respects negative origins")
    func screenLookup() {
        #expect(ScreenCoordinateMapper.screen(
            containing: CGPoint(x: -100, y: 200),
            screens: [retina, negative]
        )?.id == 2)
        #expect(ScreenCoordinateMapper.screen(
            containing: CGPoint(x: 100, y: 200),
            screens: [retina, negative]
        )?.id == 1)
    }
}
