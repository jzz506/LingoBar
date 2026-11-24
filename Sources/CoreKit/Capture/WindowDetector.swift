import CoreGraphics
import Foundation
#if canImport(ScreenCaptureKit)
import ScreenCaptureKit
#endif

/// A screen-shareable window reduced to the non-sensitive fields needed for
/// automatic window framing. Titles are optional and never logged.
public struct ShareableWindow: Sendable, Equatable, Identifiable {
    public let id: UInt32
    public let frame: CGRect
    public let layer: Int
    public let isOnScreen: Bool
    public let title: String?
    public let ownerBundleID: String?

    public init(
        id: UInt32,
        frame: CGRect,
        layer: Int,
        isOnScreen: Bool,
        title: String? = nil,
        ownerBundleID: String? = nil
    ) {
        self.id = id
        self.frame = frame
        self.layer = layer
        self.isOnScreen = isOnScreen
        self.title = title
        self.ownerBundleID = ownerBundleID
    }
}

public protocol ShareableContentProviding: Sendable {
    func windows() async throws -> [ShareableWindow]
}

/// Pure window-selection policy used by the screenshot overlay and its tests.
public enum WindowDetector {
    public static func window(
        at point: CGPoint,
        in windows: [ShareableWindow],
        excludingOwnerBundleID: String? = nil
    ) -> ShareableWindow? {
        windows
            .filter { window in
                window.layer == 0
                    && window.isOnScreen
                    && !window.frame.isEmpty
                    && window.frame.contains(point)
                    && window.ownerBundleID != excludingOwnerBundleID
            }
            .sorted { lhs, rhs in
                let lhsArea = lhs.frame.width * lhs.frame.height
                let rhsArea = rhs.frame.width * rhs.frame.height
                if lhsArea == rhsArea { return lhs.id < rhs.id }
                return lhsArea < rhsArea
            }
            .first
    }
}

#if canImport(ScreenCaptureKit)
@available(macOS 14.0, *)
public struct SystemShareableContentProvider: ShareableContentProviding {
    public init() {}

    public func windows() async throws -> [ShareableWindow] {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        return content.windows.map { window in
            ShareableWindow(
                id: window.windowID,
                frame: window.frame,
                layer: window.windowLayer,
                isOnScreen: window.isOnScreen,
                title: window.title,
                ownerBundleID: window.owningApplication?.bundleIdentifier
            )
        }
    }
}
#endif
