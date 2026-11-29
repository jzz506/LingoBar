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
        providerLabel: String = L10n.offlineVision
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
            notice: result.isEmpty ? L10n.noTextRecognized : nil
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
                failure: .recognitionFailed(L10n.ocrProviderIncomplete)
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
                    message: L10n.copyFailed
                )
            }
        }
        return OCRRunOutcome(content: content)
    }

    public func copy(text: String) async -> OCRCopyOutcome {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return OCRCopyOutcome(
                succeeded: false,
                message: L10n.noOCRTextToCopy
            )
        }
        do {
            try await writer.write(text)
            return OCRCopyOutcome(succeeded: true, message: L10n.copiedToClipboard)
        } catch {
            return OCRCopyOutcome(
                succeeded: false,
                message: L10n.copyFailed
            )
        }
    }

    private func copyMessage(for mode: OCRTextMode, success: Bool) -> String {
        guard success else {
            return L10n.copyFailed
        }
        switch mode {
        case .paragraphs:
            return L10n.copiedParagraphs
        case .raw:
            return L10n.copiedRawOCR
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