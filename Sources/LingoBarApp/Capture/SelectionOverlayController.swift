import AppKit
import CoreGraphics
import CoreKit

/// AppKit screenshot-region selector. It creates borderless windows only when
/// the user invokes a screenshot action; startup never creates an overlay.
@MainActor
final class AppKitSelectionOverlay: NSObject, SelectionRegionPresenting {
    private var windows: [SelectionOverlayWindow] = []
    private var model: SelectionOverlayModel?
    private var continuation: CheckedContinuation<ScreenSelection?, Never>?

    func selectRegion() async -> ScreenSelection? {
        await withCheckedContinuation { continuation in
            guard self.continuation == nil else {
                continuation.resume(returning: nil)
                return
            }
            self.continuation = continuation
            begin()
        }
    }

    func cancelSelection() {
        finish(with: nil)
    }

    private func begin() {
        let screens = Self.currentScreens()
        guard !screens.isEmpty else {
            finish(with: nil)
            return
        }
        let model = SelectionOverlayModel(screens: screens)
        self.model = model

        let appKitScreens = NSScreen.screens
        for (index, descriptor) in screens.enumerated() {
            guard index < appKitScreens.count else { continue }
            let screen = appKitScreens[index]
            let window = SelectionOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.acceptsMouseMovedEvents = true

            let view = SelectionOverlayView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                screen: screen,
                descriptor: descriptor
            )
            view.onBegan = { [weak self] point in
                guard let self else { return }
                self.model?.begin(at: Self.globalPoint(point, screen: screen, descriptor: descriptor))
            }
            view.onDragged = { [weak self] point in
                guard let self else { return }
                self.model?.update(to: Self.globalPoint(point, screen: screen, descriptor: descriptor))
            }
            view.onEnded = { [weak self] in
                guard let self, let selection = self.model?.finish() else {
                    self?.finish(with: nil)
                    return
                }
                self.finish(with: selection)
            }
            view.onCancelled = { [weak self] in
                self?.finish(with: nil)
            }
            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            windows.append(window)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func finish(with selection: ScreenSelection?) {
        guard let continuation else { return }
        self.continuation = nil
        model = nil
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        continuation.resume(returning: selection)
    }

    private static func globalPoint(
        _ point: CGPoint,
        screen: NSScreen,
        descriptor: ScreenDescriptor
    ) -> CGPoint {
        CGPoint(
            x: descriptor.frame.minX + point.x,
            y: descriptor.frame.minY + (screen.frame.height - point.y)
        )
    }

    private static func currentScreens() -> [ScreenDescriptor] {
        let screens = NSScreen.screens
        let primaryHeight = screens.first?.frame.maxY ?? 0
        return screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let displayID = CGDirectDisplayID(number.uint32Value)
            return ScreenDescriptor(
                id: displayID,
                frame: CGRect(
                    x: screen.frame.minX,
                    y: primaryHeight - screen.frame.maxY,
                    width: screen.frame.width,
                    height: screen.frame.height
                ),
                pixelWidth: Int(CGDisplayPixelsWide(displayID)),
                pixelHeight: Int(CGDisplayPixelsHigh(displayID))
            )
        }
    }
}

private final class SelectionOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class SelectionOverlayView: NSView {
    let screen: NSScreen
    let descriptor: ScreenDescriptor
    var onBegan: ((CGPoint) -> Void)?
    var onDragged: ((CGPoint) -> Void)?
    var onEnded: (() -> Void)?
    var onCancelled: (() -> Void)?
    private var dragStart: CGPoint?
    private var selectionLocalRect: CGRect?

    init(frame: CGRect, screen: NSScreen, descriptor: ScreenDescriptor) {
        self.screen = screen
        self.descriptor = descriptor
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        let point = convert(event.locationInWindow, from: nil)
        dragStart = point
        selectionLocalRect = .zero
        onBegan?(point)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let dragStart {
            selectionLocalRect = CGRect(
                x: min(dragStart.x, point.x),
                y: min(dragStart.y, point.y),
                width: abs(point.x - dragStart.x),
                height: abs(point.y - dragStart.y)
            ).intersection(bounds)
        }
        onDragged?(point)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        onEnded?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancelled?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        NSColor.black.withAlphaComponent(0.24).setFill()
        bounds.fill()

        guard let local = selectionLocalRect, !local.isNull, !local.isEmpty else { return }
        NSColor.white.withAlphaComponent(0.08).setFill()
        local.fill()
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: local)
        border.lineWidth = 1
        border.stroke()
    }
}
