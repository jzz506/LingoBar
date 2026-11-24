import AppKit
import Foundation
import OCRKit

/// Production pasteboard writer. It replaces the clipboard with plain text and
/// never attempts to preserve rich text, images or multiple items. It is only
/// constructed by the OCR entry point, not at app launch or in tests.
final class SystemOCRTextWriter: OCRTextWriting, @unchecked Sendable {
    init() {}

    func write(_ text: String) async throws {
        try await MainActor.run {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            guard pasteboard.setString(text, forType: .string) else {
                throw OCRTextWriteError.clipboardWriteFailed
            }
        }
    }
}

enum OCRTextWriteError: Error, Sendable {
    case clipboardWriteFailed
}
