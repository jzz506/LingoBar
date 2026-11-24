import CoreKit

struct FakePermissionProbe: PermissionProbing {
    let statuses: [PermissionKind: PermissionStatus]

    func status(for kind: PermissionKind) -> PermissionStatus {
        statuses[kind] ?? .unknown
    }
}