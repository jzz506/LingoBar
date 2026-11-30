import AppKit
import CoreGraphics
import CoreKit
import Foundation
import OCRKit
import Testing
import TranslationKit
@testable import LingoBarApp

@MainActor
private final class FakeSelectionProvider: SelectionTextProviding {
    var text: String
    var error: Error?
    init(text: String = "Hello LingoBar", error: Error? = nil) {
        self.text = text
        self.error = error
    }
    func readSelection() throws -> String {
        if let error { throw error }
        return text
    }
}

@MainActor
private final class FakePanelPresenter: TranslationPanelPresenting {
    let store: TranslationPanelStore
    private(set) var showCount = 0
    private(set) var closeCount = 0
    init(store: TranslationPanelStore) { self.store = store }
    func show() { showCount += 1 }
    func close() { closeCount += 1; store.close() }
}

@MainActor
private final class FakeInputPresenter: InputTranslationPresenting {
    private(set) var presented = false
    private(set) var prefill: String?
    var onSubmit: ((String) -> Void)?
    var onCancel: (() -> Void)?

    func presentInput(
        prefill: String,
        onSubmit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        presented = true
        self.prefill = prefill
        self.onSubmit = onSubmit
        self.onCancel = onCancel
    }
    func dismissInput() { presented = false }
}

@MainActor
private final class FakeSelectionPresenter: SelectionRegionPresenting {
    var selection: ScreenSelection?
    private(set) var cancelCount = 0
    init(selection: ScreenSelection?) { self.selection = selection }
    func selectRegion() async -> ScreenSelection? { selection }
    func cancelSelection() { cancelCount += 1 }
}

private final class FakeCapture: ScreenCapturing, @unchecked Sendable {
    let image: CGImage
    private(set) var lastScreen: ScreenDescriptor?
    private(set) var lastPixelRect: CGRect?
    init(image: CGImage) { self.image = image }
    func capture(screen: ScreenDescriptor, pixelRect: CGRect) async throws -> CapturedImage {
        lastScreen = screen
        lastPixelRect = pixelRect
        return CapturedImage(image: image, pixelSize: pixelRect.size)
    }
}

private final class FakeOCR: OCRRecognizing, @unchecked Sendable {
    var result: OCRResult
    var error: Error?
    private(set) var callCount = 0
    init(result: OCRResult) { self.result = result }
    func recognize(image: CGImage, orientation: CGImagePropertyOrientation) async throws -> OCRResult {
        callCount += 1
        if let error { throw error }
        return result
    }
}

private final class FakeHotkeyToken: HotkeyRegistration {
    let id: HotkeyID
    init(id: HotkeyID) { self.id = id }
}

private final class RecordingHotkeyRegistrar: HotkeyRegistrar, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [HotkeyID] = []
    var registrations: [HotkeyID] { lock.withLock { stored } }
    func register(_ combo: KeyCombo, id: HotkeyID) throws -> any HotkeyRegistration {
        lock.withLock { stored.append(id) }
        return FakeHotkeyToken(id: id)
    }
    func unregister(_ registration: any HotkeyRegistration) throws {
        lock.withLock { stored.removeAll { $0 == registration.id } }
    }
}

private final class RecordingWriter: OCRTextWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    var written: [String] { lock.withLock { stored } }
    func write(_ text: String) async throws {
        lock.withLock { stored.append(text) }
    }
}

@MainActor
private struct Fixture {
    let composition: AppComposition
    let store: TranslationPanelStore
    let settingsStore: InMemorySettingsStore
    let panel: FakePanelPresenter
    let input: FakeInputPresenter
    let selectionPresenter: FakeSelectionPresenter
    let capture: FakeCapture
    let ocr: FakeOCR
    let writer: RecordingWriter
    let provider: MockProvider
    let configs: [ProviderConfig]
}

private final class CapturingProvider: TranslationProvider, @unchecked Sendable {
    let descriptor: ProviderDescriptor
    private let lock = NSLock()
    private var recorded: [String?] = []

    init(id: String = "commandcode", displayName: String = "Command Code") {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: displayName,
            capabilities: [.nonStreaming, .streaming]
        )
    }

    var models: [String?] {
        lock.withLock { recorded }
    }

    func validate(configuration: ProviderConfig) throws {}

    func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        lock.withLock { recorded.append(configuration.model) }
        return TranslationResult(providerID: descriptor.id, text: "translated", isStreaming: false)
    }

    func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        lock.withLock { recorded.append(configuration.model) }
        return AsyncThrowingStream { $0.finish() }
    }
}

private struct StubModelCatalog: ProviderCatalogProviding {
    let models: [ProviderModelDescriptor]

    func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor] {
        models
    }
}

@MainActor
private func makeFixture(
    selection: String = "Hello LingoBar",
    selectionError: Error? = nil,
    selectionRegion: ScreenSelection? = nil,
    ocrText: String = "Recognized text",
    configs: [ProviderConfig]? = nil,
    provider: MockProvider = MockProvider(),
    extraProviders: [any TranslationProvider] = [],
    hotkeyRegistrar: any HotkeyRegistrar = NoopHotkeyRegistrar(),
    settings: AppSettings? = nil,
    modelIdentityResolver: (any ProviderModelIdentityResolving)? = nil
) -> Fixture {
    let store = TranslationPanelStore(settings: .defaults)
    let panel = FakePanelPresenter(store: store)
    let input = FakeInputPresenter()
    let presenter = FakeSelectionPresenter(selection: selectionRegion)
    let capture = FakeCapture(image: makeImage())
    let paragraph = OCRParagraph(
        text: ocrText,
        regions: [],
        boundingBox: NormalizedRect(x: 0, y: 0, width: 1, height: 1)
    )
    let ocr = FakeOCR(result: OCRResult(regions: [], paragraphs: [paragraph]))
    let writer = RecordingWriter()
    let registry = ProviderRegistry()
    try? registry.register(provider)
    for extra in extraProviders {
        try? registry.register(extra)
    }
    let resolvedConfigs = configs ?? [
        ProviderConfig(
            id: provider.descriptor.id,
            name: provider.descriptor.displayName,
            model: "mock",
            isEnabled: true
        )
    ]
    let settingsStore = InMemorySettingsStore()
    if let settings {
        try? settingsStore.save(settings)
    }
    let deps = AppDependencies(
        settingsStore: settingsStore,
        providerRegistry: registry,
        providerConfigurations: resolvedConfigs,
        selectionProvider: FakeSelectionProvider(text: selection, error: selectionError),
        captureService: capture,
        ocrRecognizer: ocr,
        ocrWriter: writer,
        panelStore: store,
        panelPresenter: panel,
        inputPresenter: input,
        selectionPresenter: presenter,
        hotkeyRegistrar: hotkeyRegistrar,
        modelIdentityResolver: modelIdentityResolver
    )
    let composition = AppComposition(
        dependencies: deps,
        settingsModel: SettingsModel(store: settingsStore)
    )
    return Fixture(
        composition: composition,
        store: store,
        settingsStore: settingsStore,
        panel: panel,
        input: input,
        selectionPresenter: presenter,
        capture: capture,
        ocr: ocr,
        writer: writer,
        provider: provider,
        configs: resolvedConfigs
    )
}

private func makeRegion() -> ScreenSelection {
    let screen = ScreenDescriptor(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 1000, height: 800),
        pixelWidth: 2000,
        pixelHeight: 1600
    )
    return ScreenSelection(
        screen: screen,
        rect: CGRect(x: 100, y: 100, width: 200, height: 100),
        pixelRect: CGRect(x: 200, y: 200, width: 400, height: 200)
    )
}

private func makeImage() -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(
        data: nil,
        width: 40,
        height: 40,
        bitsPerComponent: 8,
        bytesPerRow: 40 * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
    return context.makeImage()!
}

@Suite("App workflow acceptance")
@MainActor
struct AppWorkflowTests {
    @Test("Composition creates no settings window before an explicit request")
    func compositionDoesNotCreateSettingsWindowAtLaunch() {
        let fixture = makeFixture()
        #expect(fixture.composition.hasSettingsWindow == false)
    }

    @Test("Selection translation runs from the App action dispatcher")
    func selectionTranslation() async {
        let fixture = makeFixture()
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        #expect(fixture.panel.showCount > 0)
        guard case let .results(results) = fixture.store.state.content else {
            Issue.record("expected results, got \(fixture.store.state.content)")
            return
        }
        #expect(results.count == 1)
        #expect(results[0].text.contains("Hello LingoBar"))
        #expect(fixture.store.state.providerLabel == "Mock")
    }

    @Test("Failed translation keeps the configured provider identity")
    func failureKeepsProviderLabel() async {
        let provider = MockProvider(
            id: "broken",
            displayName: "Broken Provider",
            failure: .connection("offline")
        )
        let fixture = makeFixture(provider: provider)
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected an error, got \(fixture.store.state.content)")
            return
        }
        #expect(failure.summary == L10n.translationFailed)
        #expect(fixture.store.state.providerLabel == "Broken Provider")
    }

    @Test("Selection translation via menu command uses the same workflow")
    func menuCommand() async {
        let fixture = makeFixture()
        fixture.composition.dispatcher.dispatch(MenuBarCommand.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()
        guard case .results = fixture.store.state.content else {
            Issue.record("expected results")
            return
        }
    }

    @Test("Input translation presents a real input entry and submits through providers")
    func inputTranslation() async {
        let fixture = makeFixture()
        fixture.composition.dispatch(.inputTranslation)
        #expect(fixture.input.presented)

        fixture.input.onSubmit?("  Input text  ")
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .results(results) = fixture.store.state.content else {
            Issue.record("expected results, got \(fixture.store.state.content)")
            return
        }
        #expect(results[0].text.contains("Input text"))
        #expect(fixture.panel.showCount > 0)
    }

    @Test("Empty input is rejected before any provider call")
    func emptyInput() async {
        let fixture = makeFixture()
        fixture.composition.workflow.submitInput("   ")
        await fixture.composition.waitForCurrentWorkflow()
        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected an input error")
            return
        }
        #expect(failure.summary == L10n.nothingToTranslate)
        #expect(fixture.panel.showCount > 0)
    }

    @Test("Screenshot translation captures the selected pixel rect and translates OCR text")
    func screenshotTranslation() async {
        let region = makeRegion()
        let fixture = makeFixture(selectionRegion: region, ocrText: "Screen words")
        fixture.composition.dispatch(.screenshotTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        #expect(fixture.capture.lastPixelRect == region.pixelRect)
        #expect(fixture.capture.lastScreen?.id == region.screen.id)
        #expect(fixture.ocr.callCount == 1)
        guard case let .results(results) = fixture.store.state.content else {
            Issue.record("expected results, got \(fixture.store.state.content)")
            return
        }
        #expect(results[0].text.contains("Screen words"))
        #expect(fixture.store.state.providerLabel?.contains(" · OCR") == true)
    }

    @Test("Screenshot OCR runs capture, Vision boundary, OCR session, panel and clipboard writer")
    func screenshotOCR() async {
        let region = makeRegion()
        let fixture = makeFixture(selectionRegion: region, ocrText: "OCR panel text")
        fixture.composition.dispatch(.screenshotOCR)
        await fixture.composition.waitForCurrentWorkflow()

        #expect(fixture.capture.lastPixelRect == region.pixelRect)
        #expect(fixture.ocr.callCount == 1)
        guard case let .ocr(content) = fixture.store.state.content else {
            Issue.record("expected OCR content, got \(fixture.store.state.content)")
            return
        }
        #expect(content.text(for: .paragraphs) == "OCR panel text")
        #expect(content.autoCopyEnabled)
        #expect(fixture.writer.written == ["OCR panel text"])
        #expect(fixture.panel.showCount > 0)
    }

    @Test("Screenshot OCR silent mode copies without showing a panel")
    func silentScreenshotOCR() async {
        let region = makeRegion()
        let fixture = makeFixture(selectionRegion: region, ocrText: "Silent text")
        fixture.composition.dispatch(.silentScreenshotOCR)
        await fixture.composition.waitForCurrentWorkflow()

        #expect(fixture.writer.written == ["Silent text"])
        #expect(fixture.panel.showCount == 0)
    }

    @Test("No enabled provider surfaces a retryable error and never invokes a provider")
    func noProvider() async {
        let fixture = makeFixture(configs: [])
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected error")
            return
        }
        #expect(failure.summary == L10n.noProviderEnabled)
        #expect(fixture.panel.showCount > 0)
    }

    @Test("Accessibility denial explains the permission instead of crashing")
    func accessibilityDenied() async {
        let fixture = makeFixture(selectionError: SelectionCaptureError.permissionDenied)
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()
        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected permission error")
            return
        }
        #expect(failure.summary == L10n.accessibilityRequired)
        #expect(failure.detail == L10n.accessibilityRequiredDetail)
    }

    @Test("Unsupported application names the missing AX text attribute")
    func selectionUnsupportedApplication() async {
        let fixture = makeFixture(selectionError: SelectionCaptureError.unsupportedApplication)
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected unsupported-application error")
            return
        }
        #expect(failure.summary == L10n.selectionUnsupportedApplication)
        #expect(failure.detail == L10n.selectionUnsupportedApplicationDetail)
        #expect(failure.isRetryable)
    }

    @Test("Selection timeout reports the timeout instead of a generic failure")
    func selectionTimeoutMessage() async {
        let fixture = makeFixture(selectionError: SelectionCaptureError.timeout)
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected timeout error")
            return
        }
        #expect(failure.summary == L10n.selectionTimeout)
        #expect(failure.detail == L10n.selectionTimedOut)
        #expect(failure.isRetryable)
    }

    @Test("Focus change during selection asks the user to retry")
    func selectionFocusChangedMessage() async {
        let fixture = makeFixture(selectionError: SelectionCaptureError.focusChanged)
        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected focus-change error")
            return
        }
        #expect(failure.summary == L10n.selectionFocusChanged)
        #expect(failure.detail == L10n.frontmostChanged)
    }

    @Test("Shutdown cancels the active selection workflow and closes the panel")
    func shutdown() async {
        let fixture = makeFixture()
        fixture.composition.dispatch(.selectionTranslation)
        fixture.composition.shutdown()
        await fixture.composition.waitForCurrentWorkflow()

        #expect(fixture.selectionPresenter.cancelCount >= 1)
        #expect(fixture.panel.closeCount >= 1)
    }

    @Test("Hotkey action dispatches to the same workflow")
    func hotkeyDispatch() async {
        let fixture = makeFixture()
        fixture.composition.dispatchHotkey(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()
        guard case .results = fixture.store.state.content else {
            Issue.record("expected results")
            return
        }
    }

    @Test("All eight menu commands are wired, and the selection command dispatches")
    func menuWiring() async {
        let fixture = makeFixture()
        let actions = fixture.composition.menuActions()
        #expect(Set(actions.keys) == Set(MenuBarCommand.allCases))

        actions[.selectionTranslation]?()
        await fixture.composition.waitForCurrentWorkflow()
        guard case .results = fixture.store.state.content else {
            Issue.record("expected menu command to reach the translation workflow")
            return
        }
    }

    @Test("Latest request wins and the previous request is cancelled")
    func latestRequestWins() async {
        let slow = MockProvider(delayNanoseconds: 30_000_000)
        let fixture = makeFixture(provider: slow)
        fixture.composition.workflow.submitInput("first request")
        fixture.composition.workflow.submitInput("second request")
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .results(results) = fixture.store.state.content else {
            Issue.record("expected results, got \(fixture.store.state.content)")
            return
        }
        #expect(results[0].text.contains("second request"))
        #expect(!results[0].text.contains("first request"))
    }

    @Test("Production graph starts without a panel, window or registered hotkey")
    func productionGraphStartsLazily() {
        let composition = AppComposition.makeProduction()
        #expect(!composition.panelStore.state.isVisible)
        composition.shutdown()
        #expect(!composition.panelStore.state.isVisible)
    }

    @Test("Injected hotkey registrar receives registrations and actions reach the workflow")
    func hotkeyRegistrarAndDispatch() async throws {
        let registrar = RecordingHotkeyRegistrar()
        let fixture = makeFixture(hotkeyRegistrar: registrar)
        let combo = try #require(HotkeyAction.defaultCombos[.selectionTranslation])
        try fixture.composition.hotkeyManager.register(action: .selectionTranslation, combo: combo)
        #expect(registrar.registrations == [.selectionTranslation])

        fixture.composition.dispatchHotkey(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()
        guard case .results = fixture.store.state.content else {
            Issue.record("expected hotkey route to reach translation")
            return
        }
    }

    @Test("A configured default provider routes to that provider only")
    func defaultProviderRouting() async {
        let second = MockProvider(id: "second", displayName: "Second", prefix: "[SECOND] ")
        let configs = [
            ProviderConfig(id: "first", name: "First", model: "mock", isEnabled: true, sortOrder: 0),
            ProviderConfig(id: "second", name: "Second", model: "mock", isEnabled: true, sortOrder: 1)
        ]
        let fixture = makeFixture(configs: configs, extraProviders: [second])
        fixture.composition.settingsModel.update(\.defaultProviderID, "second")
        fixture.composition.settingsModel.update(\.providerConfigurations, configs)

        fixture.composition.dispatch(.selectionTranslation)
        await fixture.composition.waitForCurrentWorkflow()

        guard case let .results(results) = fixture.store.state.content else {
            Issue.record("expected results")
            return
        }
        #expect(results.map(\.providerID) == ["second"])
        #expect(results.first?.text.contains("[SECOND]") == true)
        #expect(results.first?.text.contains("[FIRST]") == false)
    }

    @Test("Legacy display-name model is repaired to the API id before any request")
    func legacyDisplayNameIsResolvedBeforeRequest() async {
        let descriptor = ProviderModelDescriptor(
            id: "deepseek/deepseek-v4.1-flash",
            displayName: "DeepSeek V4.1 Flash (latest)",
            apiFormat: .openAI,
            supportedEndpoints: ["/chat/completions", "/responses", "/messages"]
        )
        let legacy = ProviderConfig(
            id: "commandcode",
            name: "Command Code",
            model: "DeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)",
            options: ["providerType": "commandcode", "apiFormat": "openai"],
            isEnabled: true
        )
        let settings = AppSettings(
            providerConfigurations: [legacy],
            defaultProviderID: "commandcode"
        )
        let recording = CapturingProvider()
        let resolver = ProviderModelIdentityResolver(
            catalog: StubModelCatalog(models: [descriptor])
        )
        let fixture = makeFixture(
            configs: [legacy],
            extraProviders: [recording],
            settings: settings,
            modelIdentityResolver: resolver
        )

        fixture.composition.workflow.submitInput("hello")
        await fixture.composition.waitForCurrentWorkflow()

        #expect(recording.models == ["deepseek/deepseek-v4.1-flash"])
        let reloaded = fixture.settingsStore.load().providerConfigurations
        #expect(reloaded.first?.model == "deepseek/deepseek-v4.1-flash")
        #expect(reloaded.first?.options["modelDisplayName"] == "DeepSeek V4.1 Flash (latest)")
        if case .results = fixture.store.state.content {} else {
            Issue.record("expected translation results, got \(fixture.store.state.content)")
        }
    }

    @Test("An ambiguous legacy model blocks the request and asks for reselection")
    func ambiguousLegacyModelDoesNotSendRequest() async {
        let descriptorA = ProviderModelDescriptor(
            id: "deepseek/a",
            displayName: "DeepSeek V4.1 Flash (latest)"
        )
        let descriptorB = ProviderModelDescriptor(
            id: "deepseek/b",
            displayName: "DeepSeek V4.1 Flash (latest)"
        )
        let legacy = ProviderConfig(
            id: "commandcode",
            name: "Command Code",
            model: "DeepSeek V4.1 Flash (latest)",
            options: ["providerType": "commandcode"],
            isEnabled: true
        )
        let settings = AppSettings(
            providerConfigurations: [legacy],
            defaultProviderID: "commandcode"
        )
        let recording = CapturingProvider()
        let resolver = ProviderModelIdentityResolver(
            catalog: StubModelCatalog(models: [descriptorA, descriptorB])
        )
        let fixture = makeFixture(
            configs: [legacy],
            extraProviders: [recording],
            settings: settings,
            modelIdentityResolver: resolver
        )

        fixture.composition.workflow.submitInput("hello")
        await fixture.composition.waitForCurrentWorkflow()

        #expect(recording.models.isEmpty)
        guard case let .error(failure) = fixture.store.state.content else {
            Issue.record("expected a configuration error, got \(fixture.store.state.content)")
            return
        }
        #expect(failure.summary == L10n.modelSelectionNeedsAttention)
        #expect(failure.detail?.contains("多个 API 模型") == true)
        #expect(fixture.settingsStore.load().providerConfigurations.first?.model == "DeepSeek V4.1 Flash (latest)")
    }
}
