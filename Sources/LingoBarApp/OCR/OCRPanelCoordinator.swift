import CoreGraphics
import CoreKit
import Foundation
import ImageIO
import OCRKit

/// App-layer bridge between OCRKit and the reused P0-005 panel state. It does
/// not create a window, start a screenshot flow or touch a real pasteboard
/// unless its injected session is configured with a real writer.
@MainActor
final class OCRPanelCoordinator {
    private let store: TranslationPanelStore
    private let session: OCRSession
    private let providerLabel: String

    init(
        store: TranslationPanelStore,
        session: OCRSession,
        providerLabel: String = L10n.offlineVision
    ) {
        self.store = store
        self.session = session
        self.providerLabel = providerLabel

        store.onCopy = { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                _ = await self.copyCurrent()
            }
        }
    }

    /// Manual copy uses the same injected writer as auto-copy and the currently
    /// selected raw/paragraph view. It returns the sanitized feedback for tests
    /// and for callers that present a transient status.
    @discardableResult
    func copyCurrent() async -> OCRCopyOutcome? {
        guard case let .ocr(content) = store.state.content,
              let text = content.text(for: store.ocrTextMode) else {
            return nil
        }
        let outcome = await session.copy(text: text)
        store.setOCRCopyFeedback(outcome.message)
        return outcome
    }

    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation = .up
    ) async {
        store.setOCRCopyFeedback(nil)
        store.setContent(.loading)

        let options = OCRRunOptions(
            autoCopyEnabled: store.ocrAutoCopyEnabled,
            copyMode: store.ocrTextMode,
            providerLabel: providerLabel
        )
        let outcome = await session.recognize(
            image: image,
            orientation: orientation,
            options: options
        )

        if outcome.wasCancelled {
            store.setContent(.ocr(cancelledContent()))
            return
        }
        if let failure = outcome.failure {
            store.setContent(.ocr(OCRPanelContent(
                rawText: "",
                paragraphs: [],
                lowConfidenceCount: 0,
                providerLabel: providerLabel,
                autoCopyEnabled: store.ocrAutoCopyEnabled,
                failure: TranslationPanelFailure(
                    summary: L10n.ocrFailed,
                    detail: failure.errorDescription,
                    isRetryable: true
                )
            )))
            return
        }
        if let content = outcome.content {
            store.setContent(.ocr(content))
        }
    }

    private func cancelledContent() -> OCRPanelContent {
        OCRPanelContent(
            rawText: "",
            paragraphs: [],
            lowConfidenceCount: 0,
            providerLabel: providerLabel,
            autoCopyEnabled: store.ocrAutoCopyEnabled,
            notice: L10n.ocrCancelled
        )
    }
}
