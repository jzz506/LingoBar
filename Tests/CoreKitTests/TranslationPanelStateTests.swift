import CoreKit
import Foundation
import Testing

private let sampleResult = TranslationResult(
    providerID: "mock",
    text: "你好，世界。",
    detectedSource: Locale.Language(identifier: "en"),
    isStreaming: false,
    usage: Usage(inputTokens: 3, outputTokens: 5)
)

@Test
func panelStateStartsHiddenWithSafeDefaults() {
    let state = TranslationPanelState()
    #expect(state.isVisible == false)
    #expect(state.isPinned == false)
    #expect(state.width == 420)
    #expect(state.maximumHeightMode == .seventyPercent)
    #expect(state.fontScale == 1.0)
    #expect(state.positioningMode == .nearMouse)
    #expect(state.content == .empty)
    #expect(state.sourceLanguage == nil)
    #expect(state.targetLanguage == Locale.Language(identifier: "zh-Hans"))
    #expect(state.providerLabel == nil)
}

@Test
func panelStateShowHideAndCloseAreExplicit() {
    var state = TranslationPanelState()
    state.show()
    #expect(state.isVisible)
    state.hide()
    #expect(!state.isVisible)

    state.show()
    state.togglePin()
    #expect(state.isPinned)
    state.close()
    #expect(!state.isVisible)
    #expect(!state.isPinned)
}

@Test
func panelStateClampsWidthAndFontScale() {
    var state = TranslationPanelState()
    state.setWidth(100)
    #expect(state.width == 320)
    state.setWidth(5000)
    #expect(state.width == 900)

    for _ in 0..<20 { state.increaseFontScale() }
    #expect(state.fontScale == TranslationPanelState.maximumFontScale)
    for _ in 0..<20 { state.decreaseFontScale() }
    #expect(state.fontScale == TranslationPanelState.minimumFontScale)
}

@Test
func panelStateKeepsContentAndCopyText() {
    var state = TranslationPanelState()
    state.setContent(.results([sampleResult]))
    #expect(state.content.copyText == "你好，世界。")
    #expect(state.content.canRetry)

    state.setContent(.loading)
    #expect(state.content.copyText == nil)
    #expect(!state.content.canRetry)
}

@Test
func panelStateExposesOCRTextWithoutTreatingItAsTranslation() {
    let content = OCRPanelContent(
        rawText: "Hello\n世界",
        paragraphs: [OCRPanelParagraph(text: "Hello 世界", lineCount: 2, isLowConfidence: false)],
        lowConfidenceCount: 0,
        providerLabel: "Offline Vision",
        autoCopyEnabled: true
    )

    var state = TranslationPanelState(content: .ocr(content))
    #expect(state.content.copyText == "Hello 世界")
    #expect(state.content.canRetry)
    #expect(state.handle(.retry) == .retry)
}

@Test
func panelStateHandlesCommandsWithoutAppKit() {
    var state = TranslationPanelState(content: .results([sampleResult]))
    #expect(state.handle(.togglePin) == .none)
    #expect(state.isPinned)

    #expect(state.handle(.retry) == .retry)
    #expect(state.handle(.increaseFont) == .none)
    #expect(state.fontScale > 1.0)
    #expect(state.handle(.decreaseFont) == .none)
    #expect(state.handle(.close) == .close)
    #expect(!state.isVisible)
    #expect(!state.isPinned)
}

@Test
func retryIsUnavailableWithoutRetryableContent() {
    var state = TranslationPanelState(content: .empty)
    #expect(state.handle(.retry) == .none)
    state.setContent(.loading)
    #expect(state.handle(.retry) == .none)
    state.setContent(.error(TranslationPanelFailure(summary: "Network error")))
    #expect(state.handle(.retry) == .retry)
}

@Test
func panelKeyboardMapperUsesOnlyLocalCommands() {
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: KeyCode.escape, modifiers: [])) == .close)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x0D, modifiers: .command)) == .close)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x23, modifiers: .command)) == .togglePin)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x0F, modifiers: .command)) == .retry)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x18, modifiers: .command)) == .increaseFont)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x18, modifiers: [.command, .shift])) == .increaseFont)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x1B, modifiers: .command)) == .decreaseFont)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x1B, modifiers: [.command, .shift])) == nil)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x01, modifiers: .command)) == nil)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x02, modifiers: .option)) == nil)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: 0x23, modifiers: [.command, .option])) == nil)
    #expect(PanelKeyboardMapper.command(for: .init(keyCode: KeyCode.escape, modifiers: .command)) == nil)
}

@MainActor
private final class FakeDismissSource: PanelDismissEventSource {
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var handler: ((PanelDismissEvent) -> Void)?

    func start(onEvent: @escaping (PanelDismissEvent) -> Void) {
        startCount += 1
        handler = onEvent
    }

    func stop() {
        stopCount += 1
        handler = nil
    }

    func emit(_ event: PanelDismissEvent) {
        handler?(event)
    }
}

@Test @MainActor
func outsideClickDismissesOnlyUnpinnedPanels() {
    var state = TranslationPanelState()
    state.show()
    let source = FakeDismissSource()
    var dismissCount = 0
    let coordinator = PanelDismissCoordinator(
        source: source,
        isPinned: { state.isPinned },
        onDismiss: { dismissCount += 1 }
    )

    coordinator.start()
    #expect(coordinator.started)
    #expect(source.startCount == 1)

    source.emit(.outsideClick)
    #expect(dismissCount == 1)

    state.setPinned(true)
    source.emit(.outsideClick)
    #expect(dismissCount == 1)

    source.emit(.applicationResignedActive)
    #expect(dismissCount == 1)

    state.setPinned(false)
    source.emit(.applicationResignedActive)
    #expect(dismissCount == 2)

    coordinator.stop()
    #expect(!coordinator.started)
    #expect(source.stopCount == 1)

    source.emit(.outsideClick)
    #expect(dismissCount == 2)
}

@Test @MainActor
func dismissCoordinatorStartIsIdempotentAndCleanupStopsSource() {
    let source = FakeDismissSource()
    let coordinator = PanelDismissCoordinator(
        source: source,
        isPinned: { false },
        onDismiss: {}
    )
    coordinator.start()
    coordinator.start()
    #expect(source.startCount == 1)
    coordinator.stop()
    coordinator.stop()
    #expect(source.stopCount == 1)
}
