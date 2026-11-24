import CoreGraphics
import Foundation

/// A display in global Quartz points plus its pixel dimensions.
///
/// `frame` uses the global top-left-origin coordinate space used by Quartz
/// display bounds. Screens may have negative origins.
public struct ScreenDescriptor: Sendable, Equatable, Identifiable {
    public let id: UInt32
    public let frame: CGRect
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(id: UInt32, frame: CGRect, pixelWidth: Int, pixelHeight: Int) {
        self.id = id
        self.frame = frame
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }

    public var scaleX: CGFloat {
        guard frame.width > 0 else { return 1 }
        return CGFloat(pixelWidth) / frame.width
    }

    public var scaleY: CGFloat {
        guard frame.height > 0 else { return 1 }
        return CGFloat(pixelHeight) / frame.height
    }
}

/// Converts between global point rectangles and per-display pixel rectangles.
/// No AppKit/CoreGraphics global state is consulted, which keeps the math
/// testable on negative-origin and mixed-scale multi-display layouts.
public enum ScreenCoordinateMapper {
    public static func screen(
        containing point: CGPoint,
        screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        screens.first { $0.frame.contains(point) }
    }

    public static func pixelRect(
        for selection: CGRect,
        on screen: ScreenDescriptor
    ) -> CGRect? {
        let standardized = selection.standardized
        guard !standardized.isEmpty, standardized.width > 0, standardized.height > 0 else {
            return nil
        }

        let clipped = standardized.intersection(screen.frame)
        guard !clipped.isNull, !clipped.isEmpty, clipped.width > 0, clipped.height > 0 else {
            return nil
        }

        let localX = (clipped.minX - screen.frame.minX) * screen.scaleX
        let localY = (clipped.minY - screen.frame.minY) * screen.scaleY
        let width = clipped.width * screen.scaleX
        let height = clipped.height * screen.scaleY

        let bounds = CGRect(x: 0, y: 0, width: screen.pixelWidth, height: screen.pixelHeight)
        let result = CGRect(x: localX, y: localY, width: width, height: height)
            .integral
            .intersection(bounds)
        guard !result.isNull, !result.isEmpty, result.width >= 1, result.height >= 1 else {
            return nil
        }
        return result
    }

    public static func globalRect(
        forPixelRect pixelRect: CGRect,
        on screen: ScreenDescriptor
    ) -> CGRect? {
        let bounds = CGRect(x: 0, y: 0, width: screen.pixelWidth, height: screen.pixelHeight)
        let clipped = pixelRect.standardized.intersection(bounds)
        guard !clipped.isNull, !clipped.isEmpty else { return nil }

        return CGRect(
            x: screen.frame.minX + clipped.minX / screen.scaleX,
            y: screen.frame.minY + clipped.minY / screen.scaleY,
            width: clipped.width / screen.scaleX,
            height: clipped.height / screen.scaleY
        )
    }
}
