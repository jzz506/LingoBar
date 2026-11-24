import CoreGraphics
import CoreKit
import Foundation
import ImageIO
import OCRKit
import Testing
@testable import LingoBarApp

private struct CoordinatorFixedProvider: OCRRecognizing {
    let result: OCRResult

    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        result
    }
}

private struct CoordinatorFailingProvider: OCRRecognizing {
    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        throw OCRError.recognitionFailed("synthetic failure")
    }
}

private struct CoordinatorCancellingProvider: OCRRecognizing {
    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        throw CancellationError()
    }
}

private actor CoordinatorWriter: OCRTextWriting {
    private var texts: [String] = []

    func write(_ text: String) async throws {
        texts.append(text)
    }

    func recorded() -> [String] {
        texts
    }
}

private func coordinatorImage() -> CGImage {
    let context = CGContext(
        data: nil,
        width: 10,
        height: 10,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return context.makeImage()!
}

private func coordinatorResult() -> OCRResult {
    let region = OCRRegion(
        text: "你好 OCR",
        boundingBox: NormalizedRect(x: 0.1, y: 0.1, width: 0.5, height: 0.2),
        confidence: 0.9
    )
    let paragraph = OCRParagraph(
        text: "你好 OCR",
        regions: [region],
        boundingBox: region.boundingBox
    )
    return OCRResult(regions: [region], paragraphs: [paragraph])
}

@MainActor
private func makeStore(
    autoCopy: Bool = true
) -> TranslationPanelStore {
    var settings = AppSettings.defaults
    settings.ocrAutoCopyEnabled = autoCopy
    return TranslationPanelStore(settings: settings)
}

@Test @MainActor
func coordinatorMapsOCRResultIntoReusedPanelAndAutoCopies() async {
    let writer = CoordinatorWriter()
    let store = makeStore()
    let coordinator = OCRPanelCoordinator(
        store: store,
        session: OCRSession(provider: CoordinatorFixedProvider(result: coordinatorResult()), writer: writer)
    )

    await coordinator.recognize(image: coordinatorImage())

    guard case let .ocr(content) = store.state.content else {
        Issue.record("expected OCR panel content")
        return
    }
    #expect(content.rawText == "你好 OCR")
    #expect(content.paragraphs.count == 1)
    #expect(content.autoCopied == true)
    #expect(store.state.isVisible == false)
    let recorded = await writer.recorded()
    #expect(recorded == ["你好 OCR"])
}

@Test @MainActor
func coordinatorRespectsDisabledAutoCopyToggle() async {
    let writer = CoordinatorWriter()
    let store = makeStore(autoCopy: false)
    let coordinator = OCRPanelCoordinator(
        store: store,
        session: OCRSession(provider: CoordinatorFixedProvider(result: coordinatorResult()), writer: writer)
    )

    await coordinator.recognize(image: coordinatorImage())

    #expect(store.ocrAutoCopyEnabled == false)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test @MainActor
func coordinatorShowsTypedErrorWithoutCopying() async {
    let writer = CoordinatorWriter()
    let store = makeStore()
    let coordinator = OCRPanelCoordinator(
        store: store,
        session: OCRSession(provider: CoordinatorFailingProvider(), writer: writer)
    )

    await coordinator.recognize(image: coordinatorImage())

    guard case let .ocr(content) = store.state.content,
          let failure = content.failure else {
        Issue.record("expected OCR failure content")
        return
    }
    #expect(failure.summary == "OCR failed")
    #expect(failure.isRetryable)
    #expect(content.text(for: .paragraphs) == nil)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test @MainActor
func coordinatorShowsCancellationWithoutCopying() async {
    let writer = CoordinatorWriter()
    let store = makeStore()
    let coordinator = OCRPanelCoordinator(
        store: store,
        session: OCRSession(provider: CoordinatorCancellingProvider(), writer: writer)
    )

    await coordinator.recognize(image: coordinatorImage())

    guard case let .ocr(content) = store.state.content else {
        Issue.record("expected cancelled OCR content")
        return
    }
    #expect(content.notice == "OCR was cancelled.")
    #expect(content.isEmpty)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test @MainActor
func manualCopyUsesTheSelectedOCRModeAndInjectedWriter() async {
    let writer = CoordinatorWriter()
    let store = makeStore()
    let coordinator = OCRPanelCoordinator(
        store: store,
        session: OCRSession(provider: CoordinatorFixedProvider(result: coordinatorResult()), writer: writer)
    )
    await coordinator.recognize(image: coordinatorImage())

    store.setOCRAutoCopyEnabled(false)
    store.setOCRTextMode(.raw)
    let outcome = await coordinator.copyCurrent()

    #expect(outcome?.succeeded == true)
    #expect(store.ocrCopyFeedback == "Copied OCR text to the clipboard.")
    let recorded = await writer.recorded()
    #expect(recorded == ["你好 OCR", "你好 OCR"])
}

@Test @MainActor
func settingsDefaultAutoCopyAndInitialStoreStateAgree() {
    #expect(AppSettings.defaults.ocrAutoCopyEnabled)
    let store = makeStore(autoCopy: false)
    #expect(store.ocrAutoCopyEnabled == false)
    store.setOCRAutoCopyEnabled(true)
    #expect(store.ocrAutoCopyEnabled == true)
}
