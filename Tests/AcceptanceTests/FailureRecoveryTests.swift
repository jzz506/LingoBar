import CoreGraphics
import CoreKit
import Foundation
import OCRKit
import Testing
import TranslationKit
@testable import LingoBarApp

@Test("Several providers: one success and two failures remain isolated")
func orchestrationPartialSuccess() async throws {
    let counter = CallCounter()
    let registry = ProviderRegistry()
    try registry.register(MockTranslationProvider(
        id: "fast",
        name: "Fast",
        prefix: "[FAST] ",
        counter: counter
    ))
    try registry.register(MockTranslationProvider(
        id: "failing",
        name: "Failing",
        failure: .server(status: 500, requestID: "req-1")
    ))
    try registry.register(MockTranslationProvider(
        id: "slow",
        name: "Slow",
        delayNanoseconds: 400_000_000
    ))
    let configs = [
        AcceptanceHarness.config(id: "fast", name: "Fast", sortOrder: 0),
        AcceptanceHarness.config(id: "failing", name: "Failing", sortOrder: 1),
        AcceptanceHarness.config(id: "slow", name: "Slow", sortOrder: 2)
    ]
    let orchestrator = TranslationOrchestrator(
        registry: registry,
        configuration: OrchestrationConfiguration(perProviderTimeout: .milliseconds(40))
    )
    let request = AcceptanceHarness.request("partial failure check")
    let outcome = try await orchestrator.translate(request, providers: configs)

    #expect(outcome.successfulResults.count == 1)
    #expect(outcome.failures.count == 2)
    #expect(outcome.hasPartialFailure)
    #expect(outcome.runs.map(\.id) == ["fast", "failing", "slow"])
    #expect(outcome.runs[0].isSuccess)
    #expect(outcome.runs[1].state == .failed)
    #expect(outcome.runs[2].state == .timedOut)

    let state = AcceptanceHarness.panelState(from: outcome, request: request)
    guard case let .results(results) = state.content else {
        Issue.record("expected one successful result in the panel")
        return
    }
    #expect(results[0].text == "[FAST] partial failure check")
    #expect(counter.value == 1)
}

@Test("All providers fail: panel shows a retryable error without leaking input")
func orchestrationAllFailIsSanitized() async throws {
    let registry = ProviderRegistry()
    try registry.register(MockTranslationProvider(
        id: "denied",
        name: "Denied",
        failure: .unauthorized(status: 401, requestID: "req-abc")
    ))
    let config = AcceptanceHarness.config(id: "denied", name: "Denied", sortOrder: 0)
    let orchestrator = TranslationOrchestrator(registry: registry)
    let request = AcceptanceHarness.request("MY PRIVATE SENTENCE sk-should-not-appear")
    let outcome = try await orchestrator.translate(request, providers: [config])
    let state = AcceptanceHarness.panelState(from: outcome, request: request)

    guard case let .error(failure) = state.content else {
        Issue.record("expected an error panel")
        return
    }
    #expect(failure.isRetryable)
    #expect(failure.summary == "Translation failed")
    #expect(failure.detail?.contains("MY PRIVATE SENTENCE") == false)
    #expect(failure.detail?.contains("sk-should-not-appear") == false)
}

@Test("Overall cancellation returns without leaving detached work")
func orchestrationCancellation() async throws {
    let registry = ProviderRegistry()
    try registry.register(MockTranslationProvider(
        id: "one",
        name: "One",
        delayNanoseconds: 2_000_000_000
    ))
    try registry.register(MockTranslationProvider(
        id: "two",
        name: "Two",
        delayNanoseconds: 2_000_000_000
    ))
    let configs = [
        AcceptanceHarness.config(id: "one", name: "One", sortOrder: 0),
        AcceptanceHarness.config(id: "two", name: "Two", sortOrder: 1)
    ]
    let orchestrator = TranslationOrchestrator(
        registry: registry,
        configuration: OrchestrationConfiguration(perProviderTimeout: .seconds(5))
    )
    let request = AcceptanceHarness.request("cancel me")

    let task = Task { try await orchestrator.translate(request, providers: configs) }
    try await Task.sleep(nanoseconds: 50_000_000)
    task.cancel()
    let result = await task.result

    switch result {
    case let .success(outcome):
        #expect(outcome.successfulResults.isEmpty)
        #expect(outcome.runs.allSatisfy { $0.state == .cancelled || $0.state == .timedOut })
    case let .failure(error):
        #expect(error is CancellationError)
    }
}

@Test("Invalid provider configuration becomes a single failed run")
func invalidConfigurationIsPerProvider() async throws {
    let registry = ProviderRegistry()
    let config = ProviderConfig(
        id: "ghost",
        name: "Ghost",
        isEnabled: true,
        sortOrder: 0
    )
    let orchestrator = TranslationOrchestrator(registry: registry)
    let outcome = try await orchestrator.translate(
        AcceptanceHarness.request("hello"),
        providers: [config]
    )

    #expect(outcome.successfulResults.isEmpty)
    #expect(outcome.runs.count == 1)
    #expect(outcome.runs[0].state == .failed)
    if case let .provider(error)? = outcome.runs[0].error {
        #expect(error == .unknownProvider("ghost"))
    } else {
        Issue.record("expected a provider failure")
    }
}

@MainActor
@Test("Empty screenshot never reaches a provider")
func emptyScreenshotStopsBeforeProvider() async throws {
    let image = SyntheticImage.blank()
    let capture = RecordingScreenCapture(image: image)
    let screen = ScreenDescriptor(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 600, height: 240),
        pixelWidth: 600,
        pixelHeight: 240
    )
    let counter = CallCounter()
    let provider = MockTranslationProvider(id: "mock", name: "Mock", counter: counter)
    let registry = ProviderRegistry()
    try registry.register(provider)
    let config = AcceptanceHarness.config(id: "mock", name: "Mock", sortOrder: 0)
    let orchestrator = TranslationOrchestrator(registry: registry)
    let ocr = VisionOCRProvider(configuration: OCRConfiguration(
        recognitionLanguages: ["en-US"],
        recognitionLevel: .accurate,
        usesLanguageCorrection: false,
        automaticallyDetectsLanguage: true
    ))

    var caught: AcceptanceFlowError?
    do {
        _ = try await AcceptanceHarness.translateScreenshot(
            screen: screen,
            selection: CGRect(x: 0, y: 0, width: 600, height: 240),
            capture: capture,
            ocr: ocr,
            orchestrator: orchestrator,
            providers: [config]
        )
    } catch let error as AcceptanceFlowError {
        caught = error
    }
    #expect(caught == .emptyOCR)
    #expect(counter.value == 0)
}

@Test("OCR auto-copy can be disabled")
func autoCopyDisabled() async throws {
    let writer = RecordingOCRWriter()
    let session = OCRSession(provider: MockOCRProvider(result: OCRResultFixture.make()), writer: writer)
    let outcome = await session.recognize(
        image: SyntheticImage.render(),
        options: OCRRunOptions(autoCopyEnabled: false)
    )
    #expect(outcome.isSuccess)
    #expect(writer.texts.isEmpty)
    #expect(outcome.content?.autoCopied == nil)
    #expect(outcome.content?.rawText == "Hello LingoBar")
}

@Test("OCR copy failure keeps recognized content")
func autoCopyFailureKeepsContent() async throws {
    struct WriteFailure: Error {}
    let writer = RecordingOCRWriter(failure: WriteFailure())
    let session = OCRSession(provider: MockOCRProvider(result: OCRResultFixture.make()), writer: writer)
    let outcome = await session.recognize(
        image: SyntheticImage.render(),
        options: OCRRunOptions(autoCopyEnabled: true)
    )
    #expect(outcome.isSuccess)
    #expect(outcome.content?.rawText == "Hello LingoBar")
    #expect(outcome.content?.autoCopied == false)
    #expect(outcome.content?.autoCopyMessage == "OCR text could not be copied to the clipboard.")
    #expect(writer.texts.count == 1)
}

@MainActor
@Test("Low-confidence OCR is disclosed but not rewritten")
func lowConfidenceDisclosed() async throws {
    let result = OCRResultFixture.make(text: "uncertain wording", confidence: 0.12)
    let provider = MockOCRProvider(result: result)
    let writer = RecordingOCRWriter()
    let session = OCRSession(provider: provider, writer: writer)
    let store = TranslationPanelStore(ocrAutoCopyEnabled: false)
    let coordinator = OCRPanelCoordinator(store: store, session: session)

    await coordinator.recognize(image: SyntheticImage.render())

    guard case let .ocr(content) = store.state.content else {
        Issue.record("expected OCR content")
        return
    }
    #expect(content.lowConfidenceCount == 1)
    #expect(content.paragraphs.first?.isLowConfidence == true)
    #expect(content.rawText == "uncertain wording")
    #expect(content.text(for: .paragraphs) == "uncertain wording")
    #expect(writer.texts.isEmpty)
}

@MainActor
@Test("Empty OCR result produces a notice and no clipboard write")
func emptyOCRResult() async throws {
    let writer = RecordingOCRWriter()
    let session = OCRSession(provider: VisionOCRProvider(), writer: writer)
    let store = TranslationPanelStore(ocrAutoCopyEnabled: true)
    let coordinator = OCRPanelCoordinator(store: store, session: session)

    await coordinator.recognize(image: SyntheticImage.blank())

    guard case let .ocr(content) = store.state.content else {
        Issue.record("expected OCR content")
        return
    }
    #expect(content.isEmpty)
    #expect(content.notice == "No text was recognized in this image.")
    #expect(writer.texts.isEmpty)
}

@Test("Concurrent OCR sessions clean up and write exactly once each")
func concurrentOCRSessions() async throws {
    let writer = RecordingOCRWriter()
    let image = SyntheticImage.render()
    let outcomes = await withTaskGroup(of: OCRRunOutcome.self) { group in
        for index in 0..<8 {
            group.addTask {
                let session = OCRSession(
                    provider: MockOCRProvider(result: OCRResultFixture.make(text: "row \(index)")),
                    writer: writer
                )
                return await session.recognize(
                    image: image,
                    options: OCRRunOptions(autoCopyEnabled: true, copyMode: .raw)
                )
            }
        }
        var collected: [OCRRunOutcome] = []
        for await outcome in group {
            collected.append(outcome)
        }
        return collected
    }

    #expect(outcomes.count == 8)
    #expect(outcomes.allSatisfy { $0.isSuccess })
    #expect(writer.texts.count == 8)
    #expect(Set(writer.texts).count == 8)
}

@Test("Authorization and key material do not survive redaction")
func secretRedaction() {
    let raw = "Authorization: Bearer sk-super-secret-1234567890\napi_key=abc1234567890"
    let redacted = LogRedactor.redact(raw)
    #expect(redacted.contains("sk-super-secret") == false)
    #expect(redacted.contains("abc1234567890") == false)
    #expect(redacted.contains("[REDACTED]"))

    let error = ProviderError.unauthorized(status: 401, requestID: "req-1")
    #expect(error.localizedDescription.contains("sk-") == false)
}