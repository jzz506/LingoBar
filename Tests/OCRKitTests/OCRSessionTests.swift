import CoreGraphics
import CoreKit
import Foundation
import ImageIO
import OCRKit
import Testing

private struct FixedOCRProvider: OCRRecognizing {
    let result: OCRResult

    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        result
    }
}

private struct FailingOCRProvider: OCRRecognizing {
    let error: OCRError

    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        throw error
    }
}

private struct CancellingOCRProvider: OCRRecognizing {
    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        throw CancellationError()
    }
}

private actor RecordingWriter: OCRTextWriting {
    private var texts: [String] = []
    var shouldFail = false

    func write(_ text: String) async throws {
        if shouldFail {
            throw OCRTestError.clipboardWriteFailed
        }
        texts.append(text)
    }

    func recorded() -> [String] {
        texts
    }

    func setShouldFail(_ value: Bool) {
        shouldFail = value
    }
}

private enum OCRTestError: Error, Sendable {
    case clipboardWriteFailed
}

private func makeImage() -> CGImage {
    let context = CGContext(
        data: nil,
        width: 20,
        height: 20,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
    return context.makeImage()!
}

private func sampleResult() -> OCRResult {
    let high = OCRRegion(
        text: "Hello",
        boundingBox: NormalizedRect(x: 0.1, y: 0.1, width: 0.3, height: 0.1),
        confidence: 0.95
    )
    let low = OCRRegion(
        text: "世界",
        boundingBox: NormalizedRect(x: 0.1, y: 0.3, width: 0.3, height: 0.1),
        confidence: 0.2
    )
    let paragraph = OCRParagraph(
        text: "Hello 世界",
        regions: [high, low],
        boundingBox: NormalizedRect(x: 0.1, y: 0.1, width: 0.3, height: 0.3)
    )
    return OCRResult(regions: [high, low], paragraphs: [paragraph])
}

@Test func mappingSeparatesRawAndPostProcessedText() {
    let content = OCRPresentationMapper.content(
        from: sampleResult(),
        providerLabel: "Mock OCR",
        autoCopyEnabled: true
    )

    #expect(content.rawText == "Hello\n世界")
    #expect(content.paragraphs == [
        OCRPanelParagraph(text: "Hello 世界", lineCount: 2, isLowConfidence: true)
    ])
    #expect(content.lowConfidenceCount == 1)
    #expect(content.text(for: .raw) == "Hello\n世界")
    #expect(content.text(for: .paragraphs) == "Hello 世界")
}

@Test func autoCopyWritesParagraphsAndReportsSuccess() async {
    let writer = RecordingWriter()
    let session = OCRSession(provider: FixedOCRProvider(result: sampleResult()), writer: writer)

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: true, copyMode: .paragraphs)
    )

    #expect(outcome.isSuccess)
    #expect(outcome.content?.autoCopied == true)
    #expect(outcome.content?.autoCopyMessage == "Copied paragraphs to the clipboard.")
    let recorded = await writer.recorded()
    #expect(recorded == ["Hello 世界"])
}

@Test func autoCopyInRawModeWritesUntouchedRawText() async {
    let writer = RecordingWriter()
    let session = OCRSession(provider: FixedOCRProvider(result: sampleResult()), writer: writer)

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: true, copyMode: .raw)
    )

    #expect(outcome.content?.autoCopied == true)
    let recorded = await writer.recorded()
    #expect(recorded == ["Hello\n世界"])
}

@Test func disabledAutoCopyNeverWrites() async {
    let writer = RecordingWriter()
    let session = OCRSession(provider: FixedOCRProvider(result: sampleResult()), writer: writer)

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: false)
    )

    #expect(outcome.isSuccess)
    #expect(outcome.content?.autoCopied == nil)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test func emptyResultIsNotCopiedAndCarriesANotice() async {
    let writer = RecordingWriter()
    let session = OCRSession(
        provider: FixedOCRProvider(result: OCRResult(regions: [], paragraphs: [])),
        writer: writer
    )

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: true)
    )

    #expect(outcome.content?.isEmpty == true)
    #expect(outcome.content?.notice == "No text was recognized in this image.")
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test func failureIsTypedAndDoesNotCopy() async {
    let writer = RecordingWriter()
    let session = OCRSession(
        provider: FailingOCRProvider(error: .invalidImage),
        writer: writer
    )

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: true)
    )

    #expect(outcome.failure == .invalidImage)
    #expect(outcome.content == nil)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test func cancellationDoesNotCopy() async {
    let writer = RecordingWriter()
    let session = OCRSession(provider: CancellingOCRProvider(), writer: writer)

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: true)
    )

    #expect(outcome.wasCancelled)
    #expect(outcome.content == nil)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}

@Test func clipboardFailureDoesNotDiscardTheOCRResult() async {
    let writer = RecordingWriter()
    await writer.setShouldFail(true)
    let session = OCRSession(provider: FixedOCRProvider(result: sampleResult()), writer: writer)

    let outcome = await session.recognize(
        image: makeImage(),
        options: OCRRunOptions(autoCopyEnabled: true)
    )

    #expect(outcome.isSuccess)
    #expect(outcome.content?.autoCopied == false)
    #expect(outcome.content?.autoCopyMessage == "OCR text could not be copied to the clipboard.")
}

@Test func manualCopyUsesInjectedWriter() async {
    let writer = RecordingWriter()
    let session = OCRSession(provider: FixedOCRProvider(result: sampleResult()), writer: writer)

    let outcome = await session.copy(text: "manual text")

    #expect(outcome.succeeded)
    let recorded = await writer.recorded()
    #expect(recorded == ["manual text"])
}

@Test func manualCopyRejectsEmptyTextWithoutTouchingTheWriter() async {
    let writer = RecordingWriter()
    let session = OCRSession(provider: FixedOCRProvider(result: sampleResult()), writer: writer)

    let outcome = await session.copy(text: "  \n")

    #expect(!outcome.succeeded)
    let recorded = await writer.recorded()
    #expect(recorded.isEmpty)
}
