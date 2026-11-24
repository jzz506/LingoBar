import CoreGraphics
import Foundation

public struct ScreenSelection: Sendable, Equatable {
    public let screen: ScreenDescriptor
    /// Global Quartz-point rectangle.
    public let rect: CGRect
    /// Pixel rectangle local to the display.
    public let pixelRect: CGRect

    public init(screen: ScreenDescriptor, rect: CGRect, pixelRect: CGRect) {
        self.screen = screen
        self.rect = rect
        self.pixelRect = pixelRect
    }
}

public enum SelectionOverlayState: Sendable, Equatable {
    case idle
    case selecting
    case completed
    case cancelled
}

/// Headless state machine for the screenshot selection overlay. The AppKit
/// layer only forwards mouseDown/mouseDragged/mouseUp/Esc into this model.
public struct SelectionOverlayModel: Sendable {
    public let screens: [ScreenDescriptor]
    public private(set) var state: SelectionOverlayState = .idle
    public private(set) var activeScreen: ScreenDescriptor?
    public private(set) var startPoint: CGPoint?
    public private(set) var currentPoint: CGPoint?

    public init(screens: [ScreenDescriptor]) {
        self.screens = screens
    }

    public var selectionRect: CGRect? {
        guard let startPoint, let currentPoint else { return nil }
        let rect = CGRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        )
        return rect
    }

    public mutating func begin(at point: CGPoint) {
        guard state == .idle || state == .cancelled || state == .completed else { return }
        guard let screen = ScreenCoordinateMapper.screen(containing: point, screens: screens) else {
            state = .idle
            return
        }
        activeScreen = screen
        startPoint = point
        currentPoint = point
        state = .selecting
    }

    public mutating func update(to point: CGPoint) {
        guard state == .selecting, let screen = activeScreen else { return }
        currentPoint = CGPoint(
            x: min(max(point.x, screen.frame.minX), screen.frame.maxX),
            y: min(max(point.y, screen.frame.minY), screen.frame.maxY)
        )
    }

    @discardableResult
    public mutating func finish() -> ScreenSelection? {
        guard state == .selecting,
              let screen = activeScreen,
              let rect = selectionRect,
              rect.width >= 1,
              rect.height >= 1,
              let pixelRect = ScreenCoordinateMapper.pixelRect(for: rect, on: screen)
        else {
            cancel()
            return nil
        }

        state = .completed
        return ScreenSelection(screen: screen, rect: rect, pixelRect: pixelRect)
    }

    public mutating func cancel() {
        state = .cancelled
        activeScreen = nil
        startPoint = nil
        currentPoint = nil
    }

    public mutating func reset() {
        state = .idle
        activeScreen = nil
        startPoint = nil
        currentPoint = nil
    }
}
