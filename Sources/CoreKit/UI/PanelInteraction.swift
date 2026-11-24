import Foundation

public enum PanelDismissEvent: Equatable, Sendable {
    case outsideClick
    case applicationResignedActive
}

/// Injectable outside-click/resign-active source. Production uses AppKit event
/// monitors; tests use a fake and never install a real monitor.
@MainActor
public protocol PanelDismissEventSource: AnyObject {
    func start(onEvent: @escaping (PanelDismissEvent) -> Void)
    func stop()
}

/// Small policy object shared by the panel controller and tests. It owns no
/// AppKit objects and never dismisses a pinned panel.
@MainActor
public final class PanelDismissCoordinator {
    private let source: PanelDismissEventSource
    private let isPinned: () -> Bool
    private let onDismiss: () -> Void
    private var isStarted = false

    public init(
        source: PanelDismissEventSource,
        isPinned: @escaping () -> Bool,
        onDismiss: @escaping () -> Void
    ) {
        self.source = source
        self.isPinned = isPinned
        self.onDismiss = onDismiss
    }

    public var started: Bool {
        isStarted
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true
        source.start { [weak self] event in
            guard let self, self.isStarted else { return }
            self.handle(event)
        }
    }

    public func stop() {
        guard isStarted else { return }
        isStarted = false
        source.stop()
    }

    public func handle(_ event: PanelDismissEvent) {
        guard !isPinned() else { return }
        onDismiss()
    }
}
