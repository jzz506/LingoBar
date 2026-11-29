import Foundation

/// Persisted, non-sensitive permission observations.
///
/// macOS exposes a boolean trust check for Accessibility and Screen Recording;
/// it does not expose a public "not determined" versus "denied" distinction.
/// LingoBar therefore records whether the user asked it to open System Settings
/// and whether authorization was ever observed. The UI can then distinguish
/// "not checked yet" from "checked but not authorized" without inventing a
/// system state or prompting on the user's behalf.
public protocol PermissionHistoryStoring: Sendable {
    func hasAttempted(_ kind: PermissionKind) -> Bool
    func markAttempted(_ kind: PermissionKind)
    func wasAuthorized(_ kind: PermissionKind) -> Bool
    func setAuthorized(_ kind: PermissionKind, _ value: Bool)
}

public final class UserDefaultsPermissionHistory: PermissionHistoryStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix: String
    private let lock = NSLock()

    public convenience init() {
        self.init(defaults: .standard)
    }

    public init(defaults: UserDefaults, prefix: String = "LingoBar.PermissionHistory.") {
        self.defaults = defaults
        self.prefix = prefix
    }

    public func hasAttempted(_ kind: PermissionKind) -> Bool {
        lock.withLock { defaults.bool(forKey: prefix + kind.rawValue + ".attempted") }
    }

    public func markAttempted(_ kind: PermissionKind) {
        lock.withLock { defaults.set(true, forKey: prefix + kind.rawValue + ".attempted") }
    }

    public func wasAuthorized(_ kind: PermissionKind) -> Bool {
        lock.withLock { defaults.bool(forKey: prefix + kind.rawValue + ".authorized") }
    }

    public func setAuthorized(_ kind: PermissionKind, _ value: Bool) {
        lock.withLock { defaults.set(value, forKey: prefix + kind.rawValue + ".authorized") }
    }
}

public final class InMemoryPermissionHistory: PermissionHistoryStoring, @unchecked Sendable {
    private var attempted: Set<PermissionKind> = []
    private var authorized: Set<PermissionKind> = []
    private let lock = NSLock()

    public init() {}

    public func hasAttempted(_ kind: PermissionKind) -> Bool {
        lock.withLock { attempted.contains(kind) }
    }

    public func markAttempted(_ kind: PermissionKind) {
        lock.withLock { _ = attempted.insert(kind) }
    }

    public func wasAuthorized(_ kind: PermissionKind) -> Bool {
        lock.withLock { authorized.contains(kind) }
    }

    public func setAuthorized(_ kind: PermissionKind, _ value: Bool) {
        lock.withLock {
            if value {
                _ = authorized.insert(kind)
            } else {
                authorized.remove(kind)
            }
        }
    }
}