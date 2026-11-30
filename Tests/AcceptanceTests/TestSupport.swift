import CoreGraphics
import CoreKit
import CoreText
import Foundation
import ImageIO
import OCRKit
import TranslationKit

// MARK: - Test doubles

final class CallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0

    func increment() {
        lock.lock()
        storage += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

final class AcceptanceElement: AccessibilityElement {}

@MainActor
final class FixedFrontmost: FrontmostApplicationProviding {
    var pid: pid_t?

    init(pid: pid_t? = 42) {
        self.pid = pid
    }

    func frontmostApplicationPID() -> pid_t? { pid }
}

@MainActor
final class ScriptedAccessibility: AccessibilitySelecting {
    var trusted = true
    var pid: pid_t? = 42
    var element: (any AccessibilityElement)? = AcceptanceElement()
    var selectedTextValue: String?
    var selectedRangeValue: NSRange?
    var valueValue: String?
    var error: SelectionCaptureError?

    func isTrusted() -> Bool { trusted }
    func frontmostApplicationPID() -> pid_t? { pid }
    func focusedElement(appPID pid: pid_t) throws -> (any AccessibilityElement)? {
        if let error { throw error }
        return element
    }
    func focusedElementSystemWide() throws -> (any AccessibilityElement)? { nil }
    func selectedText(of element: any AccessibilityElement) throws -> String? {
        if let error { throw error }
        return selectedTextValue
    }
    func selectedTextRange(of element: any AccessibilityElement) throws -> NSRange? {
        if let error { throw error }
        return selectedRangeValue
    }
    func value(of element: any AccessibilityElement) throws -> String? {
        if let error { throw error }
        return valueValue
    }
}

struct MockTranslationProvider: TranslationProvider {
    let descriptor: ProviderDescriptor
    let prefix: String
    let failure: ProviderError?
    let delayNanoseconds: UInt64
    let counter: CallCounter

    init(
        id: String,
        name: String,
        prefix: String = "[MOCK TRANSLATION] ",
        failure: ProviderError? = nil,
        delayNanoseconds: UInt64 = 0,
        counter: CallCounter = CallCounter()
    ) {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: name,
            capabilities: [.nonStreaming, .deterministicMock]
        )
        self.prefix = prefix
        self.failure = failure
        self.delayNanoseconds = delayNanoseconds
        self.counter = counter
    }

    func validate(configuration: ProviderConfig) throws {
        guard configuration.kind == .translation else {
            throw ProviderError.invalidConfiguration("provider kind must be translation")
        }
    }

    func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        counter.increment()
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        try Task.checkCancellation()
        if let failure { throw failure }
        return TranslationResult(
            providerID: descriptor.id,
            text: prefix + request.text,
            isStreaming: false
        )
    }

    func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        throw ProviderError.unsupported("stream is not used by acceptance tests")
    }
}

final class RecordingScreenCapture: ScreenCapturing, @unchecked Sendable {
    private let lock = NSLock()
    private let image: CGImage
    private var recordedRect: CGRect?
    private var recordedScreen: ScreenDescriptor?

    init(image: CGImage) {
        self.image = image
    }

    func capture(screen: ScreenDescriptor, pixelRect: CGRect) async throws -> CapturedImage {
        lock.withLock {
            recordedRect = pixelRect
            recordedScreen = screen
        }
        return CapturedImage(image: image, pixelSize: pixelRect.size)
    }

    var lastRect: CGRect? {
        lock.lock()
        defer { lock.unlock() }
        return recordedRect
    }

    var lastScreen: ScreenDescriptor? {
        lock.lock()
        defer { lock.unlock() }
        return recordedScreen
    }
}

final class RecordingOCRWriter: OCRTextWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    private let failure: Error?

    init(failure: Error? = nil) {
        self.failure = failure
    }

    func write(_ text: String) async throws {
        lock.withLock {
            storage.append(text)
        }
        if let failure { throw failure }
    }

    var texts: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

struct MockOCRProvider: OCRRecognizing {
    let result: OCRResult
    let error: OCRError?
    let counter: CallCounter

    init(result: OCRResult, error: OCRError? = nil, counter: CallCounter = CallCounter()) {
        self.result = result
        self.error = error
        self.counter = counter
    }

    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        counter.increment()
        if let error { throw error }
        return result
    }
}

enum OCRResultFixture {
    static func make(
        text: String = "Hello LingoBar",
        confidence: Float = 0.98
    ) -> OCRResult {
        let region = OCRRegion(
            text: text,
            boundingBox: NormalizedRect(x: 0.05, y: 0.1, width: 0.7, height: 0.2),
            confidence: confidence
        )
        let paragraph = OCRParagraph(
            text: text,
            regions: [region],
            boundingBox: region.boundingBox
        )
        return OCRResult(regions: [region], paragraphs: [paragraph])
    }
}

// MARK: - Synthetic images

enum SyntheticImage {
    static func render(
        width: Int = 1000,
        height: Int = 300,
        text: String = "Hello LingoBar 2026",
        size: CGFloat = 56
    ) -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: attributes)
        )
        context.textPosition = CGPoint(x: 40, y: CGFloat(height) / 2)
        CTLineDraw(line, context)
        return context.makeImage()!
    }

    static func blank(width: Int = 600, height: Int = 240) -> CGImage {
        render(width: width, height: height, text: "", size: 40)
    }
}

// MARK: - Acceptance harness

enum AcceptanceFlowError: Error, Equatable {
    case emptyInput
    case emptyOCR
}

enum AcceptanceHarness {
    static let target = Locale.Language(identifier: "zh-Hans")

    static func request(_ text: String) -> TranslationRequest {
        TranslationRequest(text: text, target: target)
    }

    static func config(
        id: String,
        name: String,
        sortOrder: Int
    ) -> ProviderConfig {
        ProviderConfig(id: id, name: name, isEnabled: true, sortOrder: sortOrder)
    }

    static func panelState(
        from outcome: OrchestrationResult,
        request: TranslationRequest
    ) -> TranslationPanelState {
        var state = TranslationPanelState(
            settings: AppSettings(targetLanguage: request.target)
        )
        if outcome.successfulResults.isEmpty {
            let firstError = outcome.failures.first?.error?.localizedDescription
                ?? "No provider returned a translation."
            state.setContent(.error(TranslationPanelFailure(
                summary: "Translation failed",
                detail: firstError,
                isRetryable: true
            )))
        } else {
            state.setContent(.results(outcome.successfulResults))
            state.setProviderLabel(
                outcome.successfulResults.count == 1
                    ? outcome.successfulResults[0].providerID
                    : "\(outcome.successfulResults.count) providers"
            )
        }
        state.show()
        return state
    }

    /// Input-entry contract used by the acceptance test. This mirrors the
    /// required validation before a request exists; the production input UI is
    /// not implemented in P0 and is reported as a user-journey gap.
    static func translateInput(
        _ raw: String,
        orchestrator: TranslationOrchestrator,
        providers: [ProviderConfig]
    ) async throws -> TranslationPanelState {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AcceptanceFlowError.emptyInput }
        let request = request(text)
        let outcome = try await orchestrator.translate(request, providers: providers)
        return panelState(from: outcome, request: request)
    }

    static func translateScreenshot(
        screen: ScreenDescriptor,
        selection: CGRect,
        capture: any ScreenCapturing,
        ocr: any OCRRecognizing,
        orchestrator: TranslationOrchestrator,
        providers: [ProviderConfig]
    ) async throws -> TranslationPanelState {
        guard let pixelRect = ScreenCoordinateMapper.pixelRect(for: selection, on: screen) else {
            throw ScreenCaptureError.invalidSelection
        }
        let captured = try await capture.capture(screen: screen, pixelRect: pixelRect)
        let recognized = try await ocr.recognize(image: captured.image, orientation: .up)
        let text = recognized.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AcceptanceFlowError.emptyOCR }
        let request = request(text)
        let outcome = try await orchestrator.translate(request, providers: providers)
        var state = panelState(from: outcome, request: request)
        state.setProviderLabel(state.providerLabel.map { "\($0) · OCR" } ?? "OCR")
        return state
    }
}