import Foundation

/// The user can inspect the untouched recognizer output or the paragraph
/// grouping derived from it. The raw text is never rewritten by this layer.
public enum OCRTextMode: String, CaseIterable, Sendable, Equatable, Hashable {
    case paragraphs
    case raw

    public var displayName: String {
        switch self {
        case .paragraphs: return L10n.paragraphs
        case .raw: return L10n.rawOCR
        }
    }
}

/// One post-processed paragraph. `lineCount` and `isLowConfidence` are derived
/// from the raw regions so the UI can disclose uncertainty without editing text.
public struct OCRPanelParagraph: Sendable, Equatable {
    public let text: String
    public let lineCount: Int
    public let isLowConfidence: Bool

    public init(text: String, lineCount: Int, isLowConfidence: Bool) {
        self.text = text
        self.lineCount = lineCount
        self.isLowConfidence = isLowConfidence
    }
}

/// Display model for an OCR result. `rawText` is exactly the recognition output
/// joined by newlines; `paragraphs` is the explicitly labeled post-processing
/// result. Auto-copy status is presentation metadata, not OCR text.
public struct OCRPanelContent: Sendable, Equatable {
    public let rawText: String
    public let paragraphs: [OCRPanelParagraph]
    public let lowConfidenceCount: Int
    public let providerLabel: String
    public let autoCopyEnabled: Bool
    public let autoCopied: Bool?
    public let autoCopyMessage: String?
    public let notice: String?
    public let failure: TranslationPanelFailure?

    public init(
        rawText: String,
        paragraphs: [OCRPanelParagraph],
        lowConfidenceCount: Int,
        providerLabel: String,
        autoCopyEnabled: Bool,
        autoCopied: Bool? = nil,
        autoCopyMessage: String? = nil,
        notice: String? = nil,
        failure: TranslationPanelFailure? = nil
    ) {
        self.rawText = rawText
        self.paragraphs = paragraphs
        self.lowConfidenceCount = lowConfidenceCount
        self.providerLabel = providerLabel
        self.autoCopyEnabled = autoCopyEnabled
        self.autoCopied = autoCopied
        self.autoCopyMessage = autoCopyMessage
        self.notice = notice
        self.failure = failure
    }

    public var isEmpty: Bool {
        guard failure == nil else { return true }
        return rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && paragraphs.allSatisfy {
                $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
    }

    public func text(for mode: OCRTextMode) -> String? {
        guard failure == nil else { return nil }
        let value: String
        switch mode {
        case .paragraphs:
            value = paragraphs
                .map(\.text)
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
        case .raw:
            value = rawText
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value
    }
}