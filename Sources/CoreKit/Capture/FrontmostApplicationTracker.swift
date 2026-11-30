import AppKit
import Foundation

/// Supplies the process identifier of the application the user is working in.
@MainActor
public protocol FrontmostApplicationProviding: AnyObject {
    func frontmostApplicationPID() -> pid_t?
}

/// Live system frontmost application, sampled on demand.
@MainActor
public final class SystemFrontmostApplicationProvider: FrontmostApplicationProviding {
    public init() {}

    public func frontmostApplicationPID() -> pid_t? {
        NSWorkspace.shared.frontmostApplication?.processIdentifier
    }
}

/// Remembers the most recent frontmost application that is not LingoBar itself.
///
/// Opening the menu-bar menu can briefly make LingoBar the frontmost process.
/// Reading the focused element from LingoBar's own process would then fail or
/// return the wrong element, so the tracker keeps the last real target and only
/// updates it when another application activates.
@MainActor
public final class FrontmostApplicationTracker: FrontmostApplicationProviding {
    public private(set) var lastExternalPID: pid_t?

    private let source: any FrontmostApplicationProviding
    private let ownProcessIdentifier: pid_t
    private var observer: NSObjectProtocol?

    public init(
        source: any FrontmostApplicationProviding = SystemFrontmostApplicationProvider(),
        ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier,
        observesActivationNotifications: Bool = true
    ) {
        self.source = source
        self.ownProcessIdentifier = ownProcessIdentifier
        guard observesActivationNotifications else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let application = notification
                .userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let pid = application?.processIdentifier
            MainActor.assumeIsolated {
                self?.record(pid)
            }
        }
    }

    public func frontmostApplicationPID() -> pid_t? {
        record(source.frontmostApplicationPID())
        return lastExternalPID
    }

    /// Records an activation without consulting NSWorkspace. Diagnostics and
    /// tests use this hook; nothing here reads window content.
    public func record(_ pid: pid_t?) {
        guard let pid, pid != ownProcessIdentifier else { return }
        lastExternalPID = pid
    }
}
