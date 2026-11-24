import CoreGraphics
import Testing
@testable import CoreKit

private let mainScreen = PanelScreenGeometry(
    frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
    visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 850)
)

private let leftScreen = PanelScreenGeometry(
    frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
    visibleFrame: CGRect(x: -1920, y: 25, width: 1920, height: 1055)
)

@Test
func panelPositionerDefaultsAreStable() {
    let constraints = PanelSizeConstraints.standard
    #expect(constraints.minimumWidth == 320)
    #expect(constraints.defaultWidth == 420)
    #expect(constraints.maximumWidth == 900)
    #expect(constraints.maximumHeight(for: mainScreen.visibleFrame, mode: .seventyPercent) == 595)
    #expect(constraints.maximumHeight(for: mainScreen.visibleFrame, mode: .full) == 850)
}

@Test
func panelPositionerCentersOnSingleDisplay() {
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 300),
        screens: [mainScreen],
        mouse: nil,
        mode: .center
    )
    #expect(rect == CGRect(x: 510, y: 300, width: 420, height: 300))
}

@Test
func panelPositionerPlacesNearMouse() {
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 300),
        screens: [mainScreen],
        mouse: CGPoint(x: 100, y: 800),
        mode: .nearMouse
    )
    #expect(rect.origin == CGPoint(x: 112, y: 488))
}

@Test
func panelPositionerClampsAtEveryScreenEdge() {
    let positioner = PanelPositioner()
    let size = CGSize(width: 420, height: 300)

    let topLeft = positioner.position(
        requestedSize: size,
        screens: [mainScreen],
        mouse: CGPoint(x: 0, y: 900),
        mode: .nearMouse
    )
    #expect(topLeft.minX >= 0)
    #expect(topLeft.minY >= 25)
    #expect(topLeft.maxX <= 1440)
    #expect(topLeft.maxY <= 875)

    let bottomRight = positioner.position(
        requestedSize: size,
        screens: [mainScreen],
        mouse: CGPoint(x: 1440, y: 25),
        mode: .nearMouse
    )
    #expect(bottomRight.minX >= 0)
    #expect(bottomRight.minY >= 25)
    #expect(bottomRight.maxX <= 1440)
    #expect(bottomRight.maxY <= 875)
}

@Test
func panelPositionerSupportsEveryPlacementMode() {
    let positioner = PanelPositioner()
    let size = CGSize(width: 420, height: 300)
    let mouse = CGPoint(x: 200, y: 200)

    let top = positioner.position(requestedSize: size, screens: [mainScreen], mouse: mouse, mode: .top)
    #expect(top.origin == CGPoint(x: 510, y: 563))

    let bottom = positioner.position(requestedSize: size, screens: [mainScreen], mouse: mouse, mode: .bottom)
    #expect(bottom.origin == CGPoint(x: 510, y: 37))

    let left = positioner.position(requestedSize: size, screens: [mainScreen], mouse: mouse, mode: .left)
    #expect(left.origin == CGPoint(x: 12, y: 300))

    let right = positioner.position(requestedSize: size, screens: [mainScreen], mouse: mouse, mode: .right)
    #expect(right.origin == CGPoint(x: 1008, y: 300))

    let previous = positioner.position(
        requestedSize: size,
        screens: [mainScreen],
        mouse: mouse,
        mode: .previous,
        previousOrigin: CGPoint(x: 50, y: 60)
    )
    #expect(previous.origin == CGPoint(x: 50, y: 60))
}

@Test
func panelPositionerUsesNegativeCoordinateSecondaryDisplay() {
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 300),
        screens: [mainScreen, leftScreen],
        mouse: CGPoint(x: -1000, y: 800),
        mode: .nearMouse
    )
    #expect(rect.minX >= -1920)
    #expect(rect.maxX <= 0)
    #expect(rect.minY >= 25)
    #expect(rect.maxY <= 1080)
}

@Test
func panelPositionerSelectsDisplayContainingMouse() {
    let positioner = PanelPositioner()
    let size = CGSize(width: 420, height: 300)

    let onMain = positioner.position(
        requestedSize: size,
        screens: [mainScreen, leftScreen],
        mouse: CGPoint(x: 100, y: 100),
        mode: .nearMouse
    )
    #expect(onMain.minX >= 0)

    let onLeft = positioner.position(
        requestedSize: size,
        screens: [mainScreen, leftScreen],
        mouse: CGPoint(x: -100, y: 100),
        mode: .nearMouse
    )
    #expect(onLeft.maxX <= 0)
}

@Test
func panelPositionerFallsBackToCenterWhenMouseIsOutsideAllDisplays() {
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 300),
        screens: [mainScreen],
        mouse: CGPoint(x: 5000, y: 5000),
        mode: .nearMouse
    )
    #expect(rect == CGRect(x: 510, y: 300, width: 420, height: 300))
}

@Test
func panelPositionerClampsWidthAndHeight() {
    let positioner = PanelPositioner()
    let oversized = positioner.position(
        requestedSize: CGSize(width: 1200, height: 2000),
        screens: [mainScreen],
        mouse: nil,
        mode: .center
    )
    #expect(oversized.width == 900)
    #expect(oversized.height == 595)
    #expect(oversized.minY >= 25)
    #expect(oversized.maxY <= 875)

    let narrow = positioner.position(
        requestedSize: CGSize(width: 100, height: 300),
        screens: [mainScreen],
        mouse: nil,
        mode: .center
    )
    #expect(narrow.width == 320)
}

@Test
func panelPositionerSupportsFullHeightMode() {
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 2000),
        screens: [mainScreen],
        mouse: nil,
        mode: .center,
        heightMode: .full
    )
    #expect(rect.height == 850)
    #expect(rect.minY == 25)
    #expect(rect.maxY == 875)
}

@Test
func panelPositionerHandlesDisplayNarrowerThanMinimumWidth() {
    let narrowScreen = PanelScreenGeometry(
        frame: CGRect(x: 0, y: 0, width: 300, height: 600),
        visibleFrame: CGRect(x: 0, y: 25, width: 300, height: 550)
    )
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 200),
        screens: [narrowScreen],
        mouse: nil,
        mode: .center
    )
    #expect(rect.width == 300)
    #expect(rect.minX == 0)
    #expect(rect.maxX == 300)
}

@Test
func panelPositionerEmptyScreensReturnsZero() {
    let rect = PanelPositioner().position(
        requestedSize: CGSize(width: 420, height: 300),
        screens: [],
        mouse: nil,
        mode: .center
    )
    #expect(rect == .zero)
}
