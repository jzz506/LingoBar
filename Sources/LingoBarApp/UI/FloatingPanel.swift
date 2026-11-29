import AppKit
import CoreKit
import SwiftUI

/// Borderless, reusable floating panel. The controller owns exactly one instance
/// and never shows it at application startup.
@MainActor
final class FloatingPanel: NSPanel {
    var onCommand: ((PanelKeyboardCommand) -> Void)?

    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
            styleMask: [.nonactivatingPanel, .borderless, .resizable],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        hasShadow = true
        isOpaque = false
        backgroundColor = .clear
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        minSize = NSSize(width: 320, height: 120)
        maxSize = NSSize(width: 900, height: 10_000)

        self.contentView = contentView
        setAccessibilityLabel(L10n.translationPanelAccessibility)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("FloatingPanel is created programmatically")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let command = command(for: event) {
            onCommand?(command)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if let command = command(for: event) {
            onCommand?(command)
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onCommand?(.close)
    }

    private func command(for event: NSEvent) -> PanelKeyboardCommand? {
        var modifiers: KeyModifiers = []
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        return PanelKeyboardMapper.command(
            for: PanelKeyboardInput(keyCode: event.keyCode, modifiers: modifiers)
        )
    }
}

/// Owns the single panel instance and its dismissal lifecycle. All UI side
/// effects are explicit; the controller is never created at app startup.
@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    private let store: TranslationPanelStore
    private let positioner: PanelPositioner
    private let screens: () -> [PanelScreenGeometry]
    private let mouseLocation: () -> CGPoint?
    private let dismissSourceFactory: (FloatingPanel) -> PanelDismissEventSource

    private var panel: FloatingPanel?
    private var dismissCoordinator: PanelDismissCoordinator?
    private var lastOrigin: CGPoint?

    init(
        store: TranslationPanelStore,
        positioner: PanelPositioner = PanelPositioner(),
        screens: @escaping () -> [PanelScreenGeometry],
        mouseLocation: @escaping () -> CGPoint?,
        dismissSourceFactory: @escaping (FloatingPanel) -> PanelDismissEventSource
    ) {
        self.store = store
        self.positioner = positioner
        self.screens = screens
        self.mouseLocation = mouseLocation
        self.dismissSourceFactory = dismissSourceFactory
        super.init()

        store.onClose = { [weak self] in
            self?.close()
        }
        store.onLayoutChange = { [weak self] in
            self?.update()
        }
    }

    convenience init(store: TranslationPanelStore) {
        self.init(
            store: store,
            screens: {
                NSScreen.screens.map {
                    PanelScreenGeometry(frame: $0.frame, visibleFrame: $0.visibleFrame)
                }
            },
            mouseLocation: { NSEvent.mouseLocation },
            dismissSourceFactory: { AppKitPanelDismissEventSource(panel: $0) }
        )
    }

    deinit {
        let coordinator = dismissCoordinator
        let panel = panel
        MainActor.assumeIsolated {
            coordinator?.stop()
            panel?.close()
        }
    }

    var isPanelCreated: Bool {
        panel != nil
    }

    func show() {
        store.show()
        let panel = ensurePanel()
        updateFrame(forcePosition: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        startDismissMonitoring(panel: panel)
    }

    func hide() {
        store.hide()
        panel?.orderOut(nil)
        stopDismissMonitoring()
    }

    func close() {
        stopDismissMonitoring()
        store.close()
        panel?.close()
        panel = nil
        lastOrigin = nil
    }

    func update() {
        guard let panel else { return }
        panel.contentView?.layoutSubtreeIfNeeded()
        updateFrame(forcePosition: false)
    }

    private func ensurePanel() -> FloatingPanel {
        if let panel { return panel }

        let hostingView = NSHostingView(rootView: TranslationView(store: store))
        hostingView.autoresizingMask = [.width, .height]
        let panel = FloatingPanel(contentView: hostingView)
        panel.delegate = self
        panel.onCommand = { [weak self] command in
            self?.handle(command)
        }
        self.panel = panel
        return panel
    }

    func windowDidResize(_ notification: Notification) {
        guard let panel, notification.object as? NSWindow === panel else { return }
        store.recordResizedWidth(panel.frame.width)
    }

    private func handle(_ command: PanelKeyboardCommand) {
        switch command {
        case .close:
            close()
        case .togglePin:
            store.togglePin()
        case .retry:
            store.retry()
        case .increaseFont:
            store.adjustFontScale(up: true)
        case .decreaseFont:
            store.adjustFontScale(up: false)
        }
    }

    private func updateFrame(forcePosition: Bool) {
        guard let panel else { return }
        let fitting = panel.contentView?.fittingSize ?? .zero
        let requested = CGSize(
            width: store.state.width,
            height: fitting.height > 0 ? fitting.height : 0
        )
        let mode: PanelPositioningMode
        if forcePosition {
            mode = store.state.positioningMode
        } else if lastOrigin != nil {
            mode = .previous
        } else {
            mode = store.state.positioningMode
        }

        let frame = positioner.position(
            requestedSize: requested,
            screens: screens(),
            mouse: mouseLocation(),
            mode: mode,
            heightMode: store.state.maximumHeightMode,
            previousOrigin: lastOrigin
        )
        guard frame.width > 0, frame.height > 0 else { return }
        panel.setFrame(frame, display: false)
        lastOrigin = frame.origin
    }

    private func startDismissMonitoring(panel: FloatingPanel) {
        guard dismissCoordinator == nil else { return }
        let coordinator = PanelDismissCoordinator(
            source: dismissSourceFactory(panel),
            isPinned: { [weak store] in store?.state.isPinned ?? true },
            onDismiss: { [weak self] in self?.hide() }
        )
        coordinator.start()
        dismissCoordinator = coordinator
    }

    private func stopDismissMonitoring() {
        dismissCoordinator?.stop()
        dismissCoordinator = nil
    }
}

/// AppKit implementation of the injectable dismissal source. It is compiled but
/// only started by `FloatingPanelController.show()`, which this task never calls.
@MainActor
final class AppKitPanelDismissEventSource: NSObject, PanelDismissEventSource {
    private weak var panel: FloatingPanel?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var onEvent: ((PanelDismissEvent) -> Void)?
    private var isStarted = false

    init(panel: FloatingPanel) {
        self.panel = panel
        super.init()
    }

    func start(onEvent: @escaping (PanelDismissEvent) -> Void) {
        guard !isStarted else { return }
        isStarted = true
        self.onEvent = onEvent

        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { _ in
            onEvent(.outsideClick)
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] event in
            guard let self, let panel = self.panel, event.window !== panel else {
                return event
            }
            onEvent(.outsideClick)
            return event
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidResignActive),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
    }

    @objc private func applicationDidResignActive() {
        onEvent?(.applicationResignedActive)
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        NotificationCenter.default.removeObserver(
            self,
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
        onEvent = nil
    }
}