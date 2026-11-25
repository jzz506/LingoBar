import CoreKit
import Foundation
import Testing

@Suite("Core error surfaces")
struct CoreErrorSurfaceTests {
    @Test("SelectionCaptureError descriptions are privacy-safe")
    func selectionErrors() {
        let errors: [SelectionCaptureError] = [
            .noSelection, .permissionDenied, .secureInput, .timeout,
            .focusChanged, .clipboardFallbackDisabled,
            .clipboardSnapshotUnavailable, .clipboardReadFailed,
            .concurrentClipboardModification, .copyCommandFailed,
            .clipboardRestoreFailed, .accessibilityFailure(-25204)
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
            #expect(!error.localizedDescription.contains("secret"))
        }
        #expect(SelectionCaptureError.accessibilityFailure(-25204).localizedDescription.contains("-25204"))
    }

    @Test("PasteboardSnapshotError descriptions")
    func snapshotErrors() {
        let errors: [PasteboardSnapshotError] = [
            .emptyItem(index: 2),
            .missingRepresentation(type: "public.utf8-plain-text"),
            .concurrentModification,
            .restoreFailed
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
        }
        #expect(PasteboardSnapshotError.emptyItem(index: 2).localizedDescription.contains("2"))
        #expect(PasteboardSnapshotError.missingRepresentation(type: "x").localizedDescription.contains("x"))
    }

    @Test("ScreenCaptureError descriptions")
    func screenErrors() {
        #expect(ScreenCaptureError.permissionDenied.localizedDescription.contains("permission"))
        #expect(ScreenCaptureError.noDisplay(7).localizedDescription.contains("7"))
        #expect(ScreenCaptureError.invalidSelection.localizedDescription.contains("empty"))
        #expect(ScreenCaptureError.captureFailed("x").localizedDescription.contains("x"))
    }

    @Test("KeychainError descriptions")
    func keychainErrors() {
        #expect(KeychainError.osStatus(-25300).localizedDescription.contains("-25300"))
        #expect(KeychainError.invalidData.localizedDescription.contains("UTF-8"))
    }

    @Test("DatabaseError descriptions")
    func databaseErrors() {
        let errors: [DatabaseError] = [
            .openFailed(code: 14, message: "unable to open"),
            .closed,
            .sqlite(code: 1, message: "syntax"),
            .invalidMigrationPlan("descending"),
            .migrationFailed(version: 2, underlying: .unknownTable("x")),
            .unknownTable("history")
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
        }
        #expect(DatabaseError.migrationFailed(version: 2, underlying: .unknownTable("x")).localizedDescription.contains("2"))
    }

    @Test("KeyComboError descriptions")
    func keyComboErrors() {
        let errors: [KeyComboError] = [
            .malformed("x"), .missingModifier, .missingKey, .modifierOnly,
            .unsupportedModifier("Hyper"), .unsupportedKey("Media")
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
        }
    }

    @Test("HotkeyError descriptions")
    func hotkeyErrors() {
        let errors: [HotkeyError] = [
            .unknownAction, .invalidCombination, .duplicateCombination,
            .carbonConflict, .carbonStatus(-1), .registrarFailure,
            .unregistrationFailure
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
        }
        #expect(HotkeyError.carbonStatus(-1).localizedDescription.contains("-1"))
    }

    @Test("ShortcutRecordingError descriptions")
    func recordingErrors() {
        let errors: [ShortcutRecordingError] = [
            .missingModifier, .modifierOnly, .unsupportedModifier, .unsupportedKey
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
        }
    }
}