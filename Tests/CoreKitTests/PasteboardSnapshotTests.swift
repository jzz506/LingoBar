import AppKit
import Foundation
import Testing
@testable import CoreKit

private func representation(
    _ type: NSPasteboard.PasteboardType,
    _ data: Data
) -> PasteboardRepresentation {
    PasteboardRepresentation(type: type.rawValue, data: data)
}

private func item(_ representations: [PasteboardRepresentation]) -> PasteboardItemSnapshot {
    PasteboardItemSnapshot(representations: representations)
}

@Test @MainActor
func snapshotCapturesEveryItemAndRepresentationByteForByte() throws {
    let pasteboard = MockCapturePasteboard()
    let first = item([
        representation(.string, Data("hello".utf8)),
        representation(.rtf, Data([0x7B, 0x5C, 0x72, 0x74, 0x66])),
        representation(.html, Data("<b>hello</b>".utf8))
    ])
    let second = item([
        representation(.png, Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0xFF])),
        representation(.fileURL, Data("file:///tmp/example.txt".utf8))
    ])
    pasteboard.items = [first, second]

    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)
    let snapshot = try snapshotter.capture()

    #expect(snapshot.items == [first, second])
    #expect(snapshot.isComplete)
    #expect(snapshot.changeCount == 1)
}

@Test @MainActor
func snapshotRestoresItemsTypesOrderAndData() throws {
    let pasteboard = MockCapturePasteboard()
    let original = [
        item([
            representation(.string, Data("first".utf8)),
            representation(.rtf, Data([1, 2, 3])),
            representation(.html, Data("<p>first</p>".utf8))
        ]),
        item([
            representation(.fileURL, Data("file:///tmp/one".utf8)),
            representation(.string, Data("second".utf8))
        ])
    ]
    pasteboard.items = original

    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)
    let snapshot = try snapshotter.capture()
    try snapshotter.restore(snapshot, expectedChangeCount: snapshot.changeCount)

    #expect(pasteboard.items == original)
    #expect(pasteboard.restoreCallCount == 1)
    #expect(pasteboard.changeCount == 2)
}

@Test @MainActor
func snapshotDetectsChangeCountMovementDuringCapture() throws {
    let pasteboard = MockCapturePasteboard()
    pasteboard.items = [item([representation(.string, Data("old".utf8))])]
    pasteboard.onReadItems = {
        pasteboard.changeCount += 1
    }

    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)
    do {
        _ = try snapshotter.capture()
        Issue.record("Expected concurrentModification")
    } catch let error as PasteboardSnapshotError {
        #expect(error == .concurrentModification)
    }
    #expect(pasteboard.restoreCallCount == 0)
}

@Test @MainActor
func incompleteSnapshotAbortsBeforeAnyRestore() throws {
    let pasteboard = MockCapturePasteboard()
    let original = item([representation(.string, Data("keep".utf8))])
    pasteboard.items = [original]
    pasteboard.readItemsError = .missingRepresentation(type: "public.rtf")

    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)
    do {
        _ = try snapshotter.capture()
        Issue.record("Expected missingRepresentation")
    } catch let error as PasteboardSnapshotError {
        #expect(error == .missingRepresentation(type: "public.rtf"))
    }
    #expect(pasteboard.items == [original])
    #expect(pasteboard.restoreCallCount == 0)
}

@Test @MainActor
func restoreRefusesWhenTheClipboardHasNewerContent() throws {
    let pasteboard = MockCapturePasteboard()
    pasteboard.items = [item([representation(.string, Data("old".utf8))])]
    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)
    let snapshot = try snapshotter.capture()

    pasteboard.changeCount += 1
    pasteboard.items = [item([representation(.string, Data("new".utf8))])]

    do {
        try snapshotter.restore(snapshot, expectedChangeCount: snapshot.changeCount)
        Issue.record("Expected concurrentModification")
    } catch let error as PasteboardSnapshotError {
        #expect(error == .concurrentModification)
    }
    #expect(pasteboard.items == [item([representation(.string, Data("new".utf8))])])
    #expect(pasteboard.restoreCallCount == 0)
}

@Test @MainActor
func emptyPasteboardIsACompleteSnapshotAndCanBeRestored() throws {
    let pasteboard = MockCapturePasteboard()
    pasteboard.items = []
    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)

    let snapshot = try snapshotter.capture()
    #expect(snapshot.items.isEmpty)
    #expect(snapshot.isComplete)

    try snapshotter.restore(snapshot, expectedChangeCount: snapshot.changeCount)
    #expect(pasteboard.items.isEmpty)
    #expect(pasteboard.restoreCallCount == 1)
}

@Test @MainActor
func snapshotValidationRejectsItemsWithoutRepresentations() {
    let snapshot = PasteboardSnapshot(
        items: [PasteboardItemSnapshot(representations: [])],
        changeCount: 1
    )
    #expect(!snapshot.isComplete)
    do {
        try snapshot.validate()
        Issue.record("Expected emptyItem")
    } catch let error as PasteboardSnapshotError {
        #expect(error == .emptyItem(index: 0))
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test @MainActor
func restoreFailureIsReported() throws {
    let pasteboard = MockCapturePasteboard()
    pasteboard.items = [item([representation(.string, Data("old".utf8))])]
    let snapshotter = PasteboardSnapshotter(pasteboard: pasteboard)
    let snapshot = try snapshotter.capture()
    pasteboard.restoreError = .restoreFailed

    do {
        try snapshotter.restore(snapshot, expectedChangeCount: snapshot.changeCount)
        Issue.record("Expected restoreFailed")
    } catch let error as PasteboardSnapshotError {
        #expect(error == .restoreFailed)
    }
    #expect(pasteboard.restoreCallCount == 1)
}

@Test @MainActor
func multipleItemsKeepTheirOrder() throws {
    let pasteboard = MockCapturePasteboard()
    let items = (0..<4).map { index in
        item([representation(.string, Data("item-\(index)".utf8))])
    }
    pasteboard.items = items

    let snapshot = try PasteboardSnapshotter(pasteboard: pasteboard).capture()
    #expect(snapshot.items.map { $0.representations.first?.data } == items.map { $0.representations.first?.data })
}