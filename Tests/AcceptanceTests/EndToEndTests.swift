import CoreGraphics
import CoreKit
import Foundation
import OCRKit
import Testing
import TranslationKit
@testable import LingoBarApp

@MainActor
@Test("Selection: AX selection reaches a translated panel state")
func selectionTranslationEndToEnd() async throws {
    let accessibility = ScriptedAccessibility()
    accessibility.selectedTextValue = "Hello from another application"
    let reader = SelectionReader(accessibility: accessibility, frontmost: FixedFrontmost(pid: accessibility.pid))
    let selection = try reader.readSelection()

    let counter = CallCounter()
    let provider = MockTranslationProvider(id: "mock", name: "Mock", counter: counter)
    let registry = ProviderRegistry()
    try registry.register(provider)
    let config = AcceptanceHarness.config(id: "mock", name: "Mock", sortOrder: 0)
    let orchestrator = TranslationOrchestrator(registry: registry)

    let state = try await AcceptanceHarness.translateInput(
        selection,
        orchestrator: orchestrator,
        providers: [config]
    )

    #expect(counter.value == 1)
    #expect(state.isVisible)
    #expect(state.providerLabel == "mock")
    guard case let .results(results) = state.content else {
        Issue.record("expected results content")
        return
    }
    #expect(results.count == 1)
    #expect(results[0].text.contains("Hello from another application"))
}

@MainActor
@Test("Selection: empty selection never calls a provider")
func selectionEmptyDoesNotTranslate() async throws {
    let accessibility = ScriptedAccessibility()
    accessibility.selectedTextValue = nil
    accessibility.selectedRangeValue = nil
    accessibility.valueValue = nil
    let reader = SelectionReader(accessibility: accessibility, frontmost: FixedFrontmost(pid: accessibility.pid))

    var caught: SelectionCaptureError?
    do {
        _ = try reader.readSelection()
    } catch let error as SelectionCaptureError {
        caught = error
    }
    #expect(caught == .noSelection)
}

@Test("Input: text reaches a translated panel state")
func inputTranslationEndToEnd() async throws {
    let counter = CallCounter()
    let provider = MockTranslationProvider(id: "mock", name: "Mock", counter: counter)
    let registry = ProviderRegistry()
    try registry.register(provider)
    let config = AcceptanceHarness.config(id: "mock", name: "Mock", sortOrder: 0)
    let orchestrator = TranslationOrchestrator(registry: registry)

    let state = try await AcceptanceHarness.translateInput(
        "  A sentence typed by the user.  ",
        orchestrator: orchestrator,
        providers: [config]
    )

    #expect(counter.value == 1)
    #expect(state.isVisible)
    guard case let .results(results) = state.content else {
        Issue.record("expected results content")
        return
    }
    #expect(results[0].text == "[MOCK TRANSLATION] A sentence typed by the user.")
}

@Test("Input: empty text is rejected before any provider call")
func inputEmptyIsRejected() async throws {
    let counter = CallCounter()
    let provider = MockTranslationProvider(id: "mock", name: "Mock", counter: counter)
    let registry = ProviderRegistry()
    try registry.register(provider)
    let config = AcceptanceHarness.config(id: "mock", name: "Mock", sortOrder: 0)
    let orchestrator = TranslationOrchestrator(registry: registry)

    var caught: AcceptanceFlowError?
    do {
        _ = try await AcceptanceHarness.translateInput(
            "   \n\t ",
            orchestrator: orchestrator,
            providers: [config]
        )
    } catch let error as AcceptanceFlowError {
        caught = error
    }
    #expect(caught == .emptyInput)
    #expect(counter.value == 0)
}

@MainActor
@Test("Screenshot translation: capture, Vision OCR, provider, panel")
func screenshotTranslationEndToEnd() async throws {
    let image = SyntheticImage.render(text: "Hello LingoBar 2026")
    let capture = RecordingScreenCapture(image: image)
    let screen = ScreenDescriptor(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 500, height: 150),
        pixelWidth: 1000,
        pixelHeight: 300
    )
    let selection = CGRect(x: 0, y: 0, width: 500, height: 150)

    let counter = CallCounter()
    let provider = MockTranslationProvider(id: "mock", name: "Mock", counter: counter)
    let registry = ProviderRegistry()
    try registry.register(provider)
    let config = AcceptanceHarness.config(id: "mock", name: "Mock", sortOrder: 0)
    let orchestrator = TranslationOrchestrator(registry: registry)
    let ocr = VisionOCRProvider(configuration: OCRConfiguration(
        recognitionLanguages: ["en-US"],
        recognitionLevel: .accurate,
        usesLanguageCorrection: true,
        automaticallyDetectsLanguage: true
    ))

    let state = try await AcceptanceHarness.translateScreenshot(
        screen: screen,
        selection: selection,
        capture: capture,
        ocr: ocr,
        orchestrator: orchestrator,
        providers: [config]
    )

    #expect(capture.lastScreen?.id == 1)
    #expect(capture.lastRect == CGRect(x: 0, y: 0, width: 1000, height: 300))
    #expect(counter.value == 1)
    guard case let .results(results) = state.content else {
        Issue.record("expected results content")
        return
    }
    #expect(results[0].text.contains("[MOCK TRANSLATION]"))
    #expect(results[0].text.localizedCaseInsensitiveContains("LingoBar"))
    #expect(state.providerLabel?.hasSuffix("OCR") == true)
}

@MainActor
@Test("Screenshot OCR: capture, Vision OCR, paragraph, panel, writer")
func screenshotOCREndToEnd() async throws {
    let image = SyntheticImage.render(text: "Hello LingoBar 2026")
    let capture = RecordingScreenCapture(image: image)
    let screen = ScreenDescriptor(
        id: 2,
        frame: CGRect(x: 0, y: 0, width: 500, height: 150),
        pixelWidth: 1000,
        pixelHeight: 300
    )
    let selection = CGRect(x: 0, y: 0, width: 500, height: 150)
    let pixelRect = try #require(ScreenCoordinateMapper.pixelRect(for: selection, on: screen))
    let captured = try await capture.capture(screen: screen, pixelRect: pixelRect)

    let writer = RecordingOCRWriter()
    let session = OCRSession(provider: VisionOCRProvider(
        configuration: OCRConfiguration(
            recognitionLanguages: ["en-US"],
            recognitionLevel: .accurate,
            usesLanguageCorrection: true,
            automaticallyDetectsLanguage: true
        )
    ), writer: writer)
    let store = TranslationPanelStore(ocrAutoCopyEnabled: true)
    let coordinator = OCRPanelCoordinator(store: store, session: session)

    await coordinator.recognize(image: captured.image)

    guard case let .ocr(content) = store.state.content else {
        Issue.record("expected OCR content")
        return
    }
    #expect(capture.lastScreen?.id == 2)
    #expect(capture.lastRect == pixelRect)
    #expect(content.rawText.localizedCaseInsensitiveContains("LingoBar"))
    #expect(content.paragraphs.isEmpty == false)
    #expect(content.autoCopied == true)
    #expect(writer.texts.count == 1)
    #expect(writer.texts[0] == content.text(for: .paragraphs))
    #expect(content.text(for: .raw)?.contains("LingoBar") == true)
}