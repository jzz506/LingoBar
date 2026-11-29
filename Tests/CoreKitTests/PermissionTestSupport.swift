import CoreKit
import Foundation

struct FakePermissionProbe: PermissionProbing {
    let statuses: [PermissionKind: PermissionStatus]

    func status(for kind: PermissionKind) -> PermissionStatus {
        statuses[kind] ?? .unknown
    }
}

final class MutablePermissionProbe: PermissionProbing, @unchecked Sendable {
    private var values: [PermissionKind: PermissionStatus]
    private let lock = NSLock()

    init(_ values: [PermissionKind: PermissionStatus]) {
        self.values = values
    }

    func status(for kind: PermissionKind) -> PermissionStatus {
        lock.withLock { values[kind] ?? .unknown }
    }

    func set(_ kind: PermissionKind, _ status: PermissionStatus) {
        lock.withLock { values[kind] = status }
    }
}