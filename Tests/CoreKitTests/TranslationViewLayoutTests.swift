import AppKit
import CoreKit
import SwiftUI
import Testing
@testable import LingoBarApp

private func result(_ text: String, provider: String = "mock") -> TranslationResult {
    TranslationResult(providerID: provider, text: text)
}

private func ocrContent(
    raw: String = "Hello\n世界",
    paragraphs: [OCRPanelParagraph] = [
        OCRPanelParagraph(text: "Hello 世界", lineCount: 2, isLowConfidence: true)
    ]
) -> OCRPanelContent {
    OCRPanelContent(
        rawText: raw,
        paragraphs: paragraphs,
        lowConfidenceCount: paragraphs.filter(\.isLowConfidence).count,
        providerLabel: "Offline Vision",
        autoCopyEnabled: true,
        autoCopied: true,
        autoCopyMessage: "Copied paragraphs to the clipboard."
    )
}

@MainActor
private func makeHosting(
    content: TranslationPanelContent,
    width: CGFloat = 420,
    height: CGFloat = 300,
    fontScale: CGFloat = 1.0
) -> NSHostingView<AnyView> {
    _ = NSApplication.shared
    var state = TranslationPanelState(content: content)
    state.setWidth(width)
    if fontScale > 1 {
        for _ in 0..<Int(((fontScale - 1) / 0.1).rounded()) {
            state.increaseFontScale()
        }
    } else if fontScale < 1 {
        for _ in 0..<Int(((1 - fontScale) / 0.1).rounded()) {
            state.decreaseFontScale()
        }
    }
    let store = TranslationPanelStore(state: state)
    let host = NSHostingView(rootView: AnyView(TranslationView(store: store)))
    host.frame = CGRect(x: 0, y: 0, width: width, height: height)
    host.layoutSubtreeIfNeeded()
    return host
}

@Test @MainActor
func panelLayoutRendersEveryContentStateWithinWidthBounds() {
    let states: [TranslationPanelContent] = [
        .empty,
        .loading,
        .results([result("Hello, world.")]),
        .error(TranslationPanelFailure(summary: "Preview error", detail: "Synthetic detail", isRetryable: true)),
        .ocr(ocrContent()),
        .ocr(OCRPanelContent(
            rawText: "",
            paragraphs: [],
            lowConfidenceCount: 0,
            providerLabel: "Offline Vision",
            autoCopyEnabled: true,
            notice: "No text was recognized in this image."
        )),
        .ocr(OCRPanelContent(
            rawText: "",
            paragraphs: [],
            lowConfidenceCount: 0,
            providerLabel: "Offline Vision",
            autoCopyEnabled: true,
            failure: TranslationPanelFailure(
                summary: "OCR failed",
                detail: "Synthetic failure",
                isRetryable: true
            )
        ))
    ]

    for content in states {
        let host = makeHosting(content: content)
        let fitting = host.fittingSize
        #expect(fitting.width >= 320)
        #expect(fitting.width <= 900)
        #expect(fitting.height >= 120)
    }
}

@Test @MainActor
func panelLayoutSupportsMinimumDefaultAndMaximumWidths() {
    for width in [CGFloat(320), 420, 900] {
        let host = makeHosting(content: .results([result("A short result.")]), width: width)
        #expect(host.frame.width == width)
        #expect(host.fittingSize.width >= 320)
        #expect(host.fittingSize.width <= 900)
    }
}

@Test @MainActor
func panelLayoutHonorsSeventyPercentHeightProposal() {
    let longText = Array(repeating: "A deliberately long line of translation text.", count: 200)
        .joined(separator: "\n")
    let host = makeHosting(content: .results([result(longText)]), height: 595)
    let screen = PanelScreenGeometry(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 850)
    )
    let fitted = host.fittingSize
    let frame = PanelPositioner().position(
        requestedSize: fitted,
        screens: [screen],
        mouse: nil,
        mode: .center,
        heightMode: .seventyPercent
    )
    #expect(frame.height <= 595)
    #expect(fitted.height > 160)
}

@Test @MainActor
func panelLayoutKeepsLongTextScrollableRatherThanExpandingUnbounded() {
    let longText = Array(repeating: "Line", count: 500).joined(separator: "\n")
    let host = makeHosting(content: .results([result(longText)]), height: 300)
    let screen = PanelScreenGeometry(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 850)
    )
    let proposed = host.fittingSize
    let frame = PanelPositioner().position(
        requestedSize: proposed,
        screens: [screen],
        mouse: nil,
        mode: .center,
        heightMode: .seventyPercent
    )
    #expect(frame.height <= 595)
    #expect(host.frame.height == 300)
}

@Test @MainActor
func panelLayoutRendersAtFontScaleBounds() {
    for scale in [TranslationPanelState.minimumFontScale, 1.0, TranslationPanelState.maximumFontScale] {
        let host = makeHosting(
            content: .results([result("Font scaling test text.")]),
            fontScale: scale
        )
        #expect(host.fittingSize.width >= 320)
        #expect(host.fittingSize.width <= 900)
        #expect(host.fittingSize.height >= 120)
    }
}

@Test @MainActor
func panelLayoutShowsMultipleProviderCards() {
    let host = makeHosting(
        content: .results([
            result("First provider result.", provider: "alpha"),
            result("Second provider result.", provider: "beta")
        ]),
        height: 420
    )
    #expect(host.fittingSize.width >= 320)
    #expect(host.fittingSize.height >= 160)
}

@Test @MainActor
func storeRecordsUserResizeWithoutSchedulingAnotherLayoutPass() {
    var state = TranslationPanelState()
    state.show()
    let store = TranslationPanelStore(state: state)
    var layoutCalls = 0
    store.onLayoutChange = { layoutCalls += 1 }
    store.recordResizedWidth(500)
    #expect(store.state.width == 500)
    #expect(layoutCalls == 0)
    store.setWidth(700)
    #expect(store.state.width == 700)
    #expect(layoutCalls == 1)
}

@Test @MainActor
func panelLayoutRendersRawAndParagraphOCRStatesWithinBounds() {
    for mode in OCRTextMode.allCases {
        let store = TranslationPanelStore(state: TranslationPanelState(content: .ocr(ocrContent())))
        store.setOCRTextMode(mode)
        let host = NSHostingView(rootView: AnyView(TranslationView(store: store)))
        host.frame = CGRect(x: 0, y: 0, width: 420, height: 320)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 320)
        #expect(host.fittingSize.width <= 900)
        #expect(host.fittingSize.height >= 120)
    }
}

@Test @MainActor
func panelLayoutKeepsLongOCRTextScrollableRatherThanExpandingUnbounded() {
    let longParagraph = Array(repeating: "这是一段很长的离线 OCR 文本。", count: 180)
        .joined(separator: "\n")
    let content = ocrContent(
        raw: longParagraph,
        paragraphs: [OCRPanelParagraph(text: longParagraph, lineCount: 180, isLowConfidence: false)]
    )
    let host = makeHosting(content: .ocr(content), height: 595)
    let screen = PanelScreenGeometry(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 850)
    )
    let frame = PanelPositioner().position(
        requestedSize: host.fittingSize,
        screens: [screen],
        mouse: nil,
        mode: .center,
        heightMode: .seventyPercent,
        previousOrigin: nil
    )
    #expect(frame.height <= 850 * 0.70 + 0.5)
    #expect(frame.width >= 320)
    #expect(frame.width <= 900)
}
