import AppKit
import Foundation

// MARK: - Snapshot value types

public struct PasteboardRepresentation: Equatable, Sendable {
    public let type: String
    public let data: Data

    public init(type: String, data: Data) {
        self.type = type
        self.data = data
    }
}

public struct PasteboardItemSnapshot: Equatable, Sendable {
    /// Representation order matches the source pasteboard item.
    public let representations: [PasteboardRepresentation]

    public init(representations: [PasteboardRepresentation]) {
        self.representations = representations
    }
}

/// A complete, in-memory copy of every item and every representation that was
/// readable at capture time. It is never written to disk and never logged.
public struct PasteboardSnapshot: Equatable, Sendable {
    public let items: [PasteboardItemSnapshot]
    public let changeCount: Int

    public init(items: [PasteboardItemSnapshot], changeCount: Int) {
        self.items = items
        self.changeCount = changeCount
    }

    public var isComplete: Bool {
        items.allSatisfy { !$0.representations.isEmpty }
    }

    public func validate() throws {
        for (index, item) in items.enumerated() where item.representations.isEmpty {
            throw PasteboardSnapshotError.emptyItem(index: index)
        }
    }
}

public enum PasteboardSnapshotError: Error, Equatable, Sendable, LocalizedError {
    case emptyItem(index: Int)
    case missingRepresentation(type: String)
    case concurrentModification
    case restoreFailed

    public var errorDescription: String? {
        switch self {
        case let .emptyItem(index):
            return "Clipboard item \(index) has no readable representations"
        case let .missingRepresentation(type):
            return "Clipboard representation \(type) could not be read"
        case .concurrentModification:
            return "The clipboard changed while it was being captured"
        case .restoreFailed:
            return "The clipboard snapshot could not be restored"
        }
    }
}

// MARK: - Test seam

@MainActor
public protocol PasteboardAccess: AnyObject {
    var changeCount: Int { get }
    func readItems() throws -> [PasteboardItemSnapshot]
    func readString() -> String?
    func restore(_ snapshot: PasteboardSnapshot) throws
}

// MARK: - Snapshotter

@MainActor
public final class PasteboardSnapshotter {
    private let pasteboard: PasteboardAccess

    public init(pasteboard: PasteboardAccess) {
        self.pasteboard = pasteboard
    }

    public var currentChangeCount: Int {
        pasteboard.changeCount
    }

    public func capture() throws -> PasteboardSnapshot {
        let start = pasteboard.changeCount
        let items = try pasteboard.readItems()

        // A single changeCount read before and after catches the common case of a
        // user copy arriving while representations are being materialised. It is
        // not an atomic transaction; external writers can still race a restore.
        guard pasteboard.changeCount == start else {
            throw PasteboardSnapshotError.concurrentModification
        }

        let snapshot = PasteboardSnapshot(items: items, changeCount: start)
        try snapshot.validate()
        return snapshot
    }

    /// Restores only when the clipboard still has the changeCount observed after
    /// the fallback's copy command. A newer user write is never overwritten.
    public func restore(_ snapshot: PasteboardSnapshot, expectedChangeCount: Int) throws {
        guard pasteboard.changeCount == expectedChangeCount else {
            throw PasteboardSnapshotError.concurrentModification
        }
        try pasteboard.restore(snapshot)
    }

    public func readString() -> String? {
        pasteboard.readString()
    }
}

// MARK: - Production pasteboard adapter

@MainActor
public final class SystemPasteboard: PasteboardAccess {
    private let pasteboard: NSPasteboard

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    public var changeCount: Int {
        pasteboard.changeCount
    }

    public func readItems() throws -> [PasteboardItemSnapshot] {
        guard let items = pasteboard.pasteboardItems else {
            return []
        }

        return try items.enumerated().map { index, item in
            guard !item.types.isEmpty else {
                throw PasteboardSnapshotError.emptyItem(index: index)
            }

            var representations: [PasteboardRepresentation] = []
            representations.reserveCapacity(item.types.count)
            for type in item.types {
                guard let data = item.data(forType: type) else {
                    throw PasteboardSnapshotError.missingRepresentation(type: type.rawValue)
                }
                representations.append(
                    PasteboardRepresentation(type: type.rawValue, data: data)
                )
            }
            return PasteboardItemSnapshot(representations: representations)
        }
    }

    public func readString() -> String? {
        pasteboard.string(forType: .string)
    }

    public func restore(_ snapshot: PasteboardSnapshot) throws {
        // Build every item first. If any representation fails, the current
        // clipboard is left untouched.
        let restoredItems: [NSPasteboardItem] = try snapshot.items.map { itemSnapshot in
            let item = NSPasteboardItem()
            for representation in itemSnapshot.representations {
                let type = NSPasteboard.PasteboardType(representation.type)
                guard item.setData(representation.data, forType: type) else {
                    throw PasteboardSnapshotError.restoreFailed
                }
            }
            return item
        }

        pasteboard.clearContents()
        if !restoredItems.isEmpty {
            guard pasteboard.writeObjects(restoredItems) else {
                throw PasteboardSnapshotError.restoreFailed
            }
        }
    }
}