import CoreGraphics
import CoreKit
import Foundation
import ImageIO

/// Injected clipboard boundary. Production uses NSPasteboard; tests use a
/// recorder so no headless test can modify the user's real pasteboard.
public protocol OCRTextWriting: Sendable {
    func write(_ text: String) async throws
}

public struct OCRRunOptions: Sendable, Equatable {
    public let autoCopyEnabled: Bool
    public let copyMode: OCRTextMode
    public let providerLabel: String

    public init(
        autoCopyEnabled: Bool,
        copyMode: OCRTextMode = .paragraphs,
        providerLabel: String = "Offline Vision"
    ) {
        self.autoCopyEnabled = autoCopyEnabled
        self.copyMode = copyMode
        self.providerLabel = providerLabel
    }
}

public struct OCRRunOutcome: Sendable, Equatable {
    public let content: OCRPanelContent?
    public let failure: OCRError?
    public let wasCancelled: Bool

    public init(
        content: OCRPanelContent? = nil,
        failure: OCRError? = nil,
        wasCancelled: Bool = false
    ) {
        self.content = content
        self.failure = failure
        self.wasCancelled = wasCancelled
    }

    public var isSuccess: Bool {
        content != nil && failure == nil && !wasCancelled
    }
}

public struct OCRCopyOutcome: Sendable, Equatable {
    public let succeeded: Bool
    public let message: String

    public init(succeeded: Bool, message: String) {
        self.succeeded = succeeded
        self.message = message
    }
}

/// Maps the recognizer result to the display model. Raw text preserves the
/// provider's region order and characters; paragraphs are labeled post-processing.
public enum OCRPresentationMapper {
    public static func content(
        from result: OCRResult,
        providerLabel: String,
        autoCopyEnabled: Bool
    ) -> OCRPanelContent {
        let rawText = result.regions.map(\.text).joined(separator: "\n")
        let paragraphs = result.paragraphs.map {
            OCRPanelParagraph(
                text: $0.text,
                lineCount: $0.regions.count,
                isLowConfidence: $0.isLowConfidence
            )
        }
        return OCRPanelContent(
            rawText: rawText,
            paragraphs: paragraphs,
            lowConfidenceCount: result.lowConfidenceRegions.count,
            providerLabel: providerLabel,
            autoCopyEnabled: autoCopyEnabled,
            notice: result.isEmpty ? "No text was recognized in this image." : nil
        )
    }
}

/// Headless OCR orchestration: recognition, result mapping and the explicit
/// auto-copy decision. It never touches AppKit or a real pasteboard by itself.
public final class OCRSession: Sendable {
    private let provider: any OCRRecognizing
    private let writer: any OCRTextWriting

    public init(provider: any OCRRecognizing, writer: any OCRTextWriting) {
        self.provider = provider
        self.writer = writer
    }

    public func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation = .up,
        options: OCRRunOptions
    ) async -> OCRRunOutcome {
        if Task.isCancelled {
            return OCRRunOutcome(wasCancelled: true)
        }

        let result: OCRResult
        do {
            try Task.checkCancellation()
            result = try await provider.recognize(image: image, orientation: orientation)
        } catch is CancellationError {
            return OCRRunOutcome(wasCancelled: true)
        } catch let error as OCRError {
            if Task.isCancelled {
                return OCRRunOutcome(wasCancelled: true)
            }
            return OCRRunOutcome(failure: error)
        } catch {
            return OCRRunOutcome(
                failure: .recognitionFailed("The OCR provider did not complete")
            )
        }

        var content = OCRPresentationMapper.content(
            from: result,
            providerLabel: options.providerLabel,
            autoCopyEnabled: options.autoCopyEnabled
        )

        guard !content.isEmpty else {
            return OCRRunOutcome(content: content)
        }
        guard options.autoCopyEnabled else {
            return OCRRunOutcome(content: content)
        }

        if let text = content.text(for: options.copyMode) {
            do {
                try Task.checkCancellation()
                try await writer.write(text)
                content = replacingCopyStatus(
                    in: content,
                    copied: true,
                    message: copyMessage(for: options.copyMode, success: true)
                )
            } catch {
                if Task.isCancelled {
                    return OCRRunOutcome(wasCancelled: true)
                }
                content = replacingCopyStatus(
                    in: content,
                    copied: false,
                    message: "OCR text could not be copied to the clipboard."
                )
            }
        }
        return OCRRunOutcome(content: content)
    }

    public func copy(text: String) async -> OCRCopyOutcome {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return OCRCopyOutcome(
                succeeded: false,
                message: "There is no OCR text to copy."
            )
        }
        do {
            try await writer.write(text)
            return OCRCopyOutcome(succeeded: true, message: "Copied OCR text to the clipboard.")
        } catch {
            return OCRCopyOutcome(
                succeeded: false,
                message: "OCR text could not be copied to the clipboard."
            )
        }
    }

    private func copyMessage(for mode: OCRTextMode, success: Bool) -> String {
        guard success else {
            return "OCR text could not be copied to the clipboard."
        }
        switch mode {
        case .paragraphs:
            return "Copied paragraphs to the clipboard."
        case .raw:
            return "Copied raw OCR to the clipboard."
        }
    }

    private func replacingCopyStatus(
        in content: OCRPanelContent,
        copied: Bool,
        message: String
    ) -> OCRPanelContent {
        OCRPanelContent(
            rawText: content.rawText,
            paragraphs: content.paragraphs,
            lowConfidenceCount: content.lowConfidenceCount,
            providerLabel: content.providerLabel,
            autoCopyEnabled: content.autoCopyEnabled,
            autoCopied: copied,
            autoCopyMessage: message,
            notice: content.notice,
            failure: content.failure
        )
    }
}