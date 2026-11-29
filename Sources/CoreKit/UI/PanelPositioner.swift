import CoreGraphics
import Foundation

/// The geometry of one display as reported by AppKit. Frames use the global
/// screen coordinate space (origin at the main display's lower-left, in points),
/// so displays to the left or below may have negative coordinates.
public struct PanelScreenGeometry: Equatable, Sendable {
    public let frame: CGRect
    public let visibleFrame: CGRect

    public init(frame: CGRect, visibleFrame: CGRect) {
        self.frame = frame
        self.visibleFrame = visibleFrame
    }
}

/// Placement modes exposed by the panel settings and the first-run default.
public enum PanelPositioningMode: String, Codable, CaseIterable, Sendable {
    case nearMouse
    case center
    case top
    case bottom
    case left
    case right
    case previous

    public var displayName: String {
        switch self {
        case .nearMouse: return L10n.positionNearMouse
        case .center: return L10n.positionCenter
        case .top: return L10n.positionTop
        case .bottom: return L10n.positionBottom
        case .left: return L10n.positionLeft
        case .right: return L10n.positionRight
        case .previous: return L10n.positionPrevious
        }
    }
}

/// Whether the panel may grow to the full visible height or only the default
/// 70% band.
public enum PanelMaximumHeightMode: String, Codable, CaseIterable, Sendable {
    case seventyPercent
    case full

    public var ratio: CGFloat {
        switch self {
        case .seventyPercent: return 0.70
        case .full: return 1.0
        }
    }
}

/// The single source of truth for panel width and maximum-height constraints.
/// It is pure so tests can exercise every display geometry without AppKit.
public struct PanelSizeConstraints: Equatable, Sendable {
    public var minimumWidth: CGFloat
    public var defaultWidth: CGFloat
    public var maximumWidth: CGFloat
    public var minimumHeight: CGFloat
    public var defaultHeight: CGFloat

    public init(
        minimumWidth: CGFloat = 320,
        defaultWidth: CGFloat = 420,
        maximumWidth: CGFloat = 900,
        minimumHeight: CGFloat = 120,
        defaultHeight: CGFloat = 320
    ) {
        self.minimumWidth = minimumWidth
        self.defaultWidth = defaultWidth
        self.maximumWidth = maximumWidth
        self.minimumHeight = minimumHeight
        self.defaultHeight = defaultHeight
    }

    public static let standard = PanelSizeConstraints()

    /// Clamps width to 320...900 and never wider than the display's usable area.
    /// If a display is narrower than 320 points, the display wins.
    public func clampedWidth(_ requested: CGFloat, availableWidth: CGFloat) -> CGFloat {
        let usableWidth = max(1, availableWidth)
        let upper = min(maximumWidth, usableWidth)
        let lower = min(minimumWidth, upper)
        let candidate = requested.isFinite ? requested : defaultWidth
        return min(max(candidate, lower), upper)
    }

    public func maximumHeight(
        for visibleFrame: CGRect,
        mode: PanelMaximumHeightMode
    ) -> CGFloat {
        max(1, visibleFrame.height * mode.ratio)
    }

    /// Produces the size that will actually be placed. A zero or non-finite
    /// height means "adaptive default"; the controller normally supplies the
    /// hosting view's fitting height instead.
    public func clampedSize(
        _ requested: CGSize,
        in visibleFrame: CGRect,
        mode: PanelMaximumHeightMode
    ) -> CGSize {
        let width = clampedWidth(requested.width, availableWidth: visibleFrame.width)
        let maxHeight = maximumHeight(for: visibleFrame, mode: mode)
        let lowerHeight = min(minimumHeight, maxHeight)
        let candidate = requested.height.isFinite && requested.height > 0
            ? requested.height
            : min(defaultHeight, maxHeight)
        let height = min(max(candidate, lowerHeight), maxHeight)
        return CGSize(width: width, height: height)
    }
}

/// Pure panel placement. The controller injects screens and the mouse point;
/// unit tests never query or mutate the real display configuration.
public struct PanelPositioner: Sendable {
    public var constraints: PanelSizeConstraints
    public var edgeInset: CGFloat

    public init(
        constraints: PanelSizeConstraints = .standard,
        edgeInset: CGFloat = 12
    ) {
        self.constraints = constraints
        self.edgeInset = edgeInset
    }

    /// Chooses the display containing the point, or the first display when the
    /// point is outside every known frame. Callers document that fallback as
    /// "center on the first screen".
    public func screen(
        containing point: CGPoint?,
        in screens: [PanelScreenGeometry]
    ) -> PanelScreenGeometry? {
        guard !screens.isEmpty else { return nil }
        guard let point else { return screens[0] }
        return screens.first(where: { $0.frame.contains(point) }) ?? screens[0]
    }

    public func position(
        requestedSize: CGSize,
        screens: [PanelScreenGeometry],
        mouse: CGPoint?,
        mode: PanelPositioningMode,
        heightMode: PanelMaximumHeightMode = .seventyPercent,
        previousOrigin: CGPoint? = nil
    ) -> CGRect {
        guard let screen = screen(containing: mouse, in: screens) else {
            return .zero
        }

        let visible = screen.visibleFrame
        let size = constraints.clampedSize(
            requestedSize,
            in: visible,
            mode: heightMode
        )
        let isMouseInsideScreen = mouse.map { screen.frame.contains($0) } ?? false

        var effectiveMode = mode
        if mode == .nearMouse && !isMouseInsideScreen {
            // Documented fallback: a pointer outside every display centers the
            // panel on the first known screen instead of guessing a coordinate.
            effectiveMode = .center
        }

        let origin: CGPoint
        switch effectiveMode {
        case .nearMouse:
            if let mouse, isMouseInsideScreen {
                origin = CGPoint(
                    x: mouse.x + edgeInset,
                    y: mouse.y - size.height - edgeInset
                )
            } else {
                origin = centeredOrigin(for: size, in: visible)
            }
        case .center:
            origin = centeredOrigin(for: size, in: visible)
        case .top:
            origin = CGPoint(
                x: visible.midX - size.width / 2,
                y: visible.maxY - size.height - edgeInset
            )
        case .bottom:
            origin = CGPoint(
                x: visible.midX - size.width / 2,
                y: visible.minY + edgeInset
            )
        case .left:
            origin = CGPoint(
                x: visible.minX + edgeInset,
                y: visible.midY - size.height / 2
            )
        case .right:
            origin = CGPoint(
                x: visible.maxX - size.width - edgeInset,
                y: visible.midY - size.height / 2
            )
        case .previous:
            origin = previousOrigin ?? centeredOrigin(for: size, in: visible)
        }

        let x = min(max(origin.x, visible.minX), max(visible.minX, visible.maxX - size.width))
        let y = min(max(origin.y, visible.minY), max(visible.minY, visible.maxY - size.height))
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func centeredOrigin(for size: CGSize, in visible: CGRect) -> CGPoint {
        CGPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        )
    }
}
