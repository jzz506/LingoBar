import Combine
import CoreKit
import Foundation

/// Observable adapter around the pure `TranslationPanelState`. It keeps AppKit
/// and SwiftUI out of CoreKit while exposing one place for injected actions.
@MainActor
final class TranslationPanelStore: ObservableObject {
    @Published private(set) var state: TranslationPanelState

    /// All callbacks are injected. `nil` means the corresponding control is
    /// disabled rather than pretending an action succeeded.
    var onClose: (() -> Void)?
    var onRetry: (() -> Void)?
    var onCopy: ((String) -> Void)?
    /// Called when a state change can alter the panel's fitting size. The
    /// controller uses it to resize the existing panel instead of recreating it.
    var onLayoutChange: (() -> Void)?

    init(state: TranslationPanelState = TranslationPanelState()) {
        self.state = state
    }

    convenience init(settings: AppSettings, content: TranslationPanelContent = .empty) {
        self.init(state: TranslationPanelState(settings: settings, content: content))
    }

    var canRetry: Bool {
        onRetry != nil && state.content.canRetry
    }

    var canCopy: Bool {
        onCopy != nil && state.content.copyText != nil
    }

    var statusText: String {
        switch state.content {
        case .empty:
            return state.providerLabel == nil ? "Preview only — no provider connected" : "Ready"
        case .loading:
            return "Translating…"
        case let .results(results):
            let count = results.count
            let noun = count == 1 ? "result" : "results"
            if let provider = state.providerLabel {
                return "\(count) \(noun) • \(provider)"
            }
            return "\(count) \(noun) • preview data, no provider connected"
        case .error:
            return "Translation failed"
        }
    }

    func show() {
        state.show()
    }

    func hide() {
        state.hide()
    }

    /// Closes without invoking the controller callback. The controller calls
    /// this while tearing down its own panel to avoid a close/re-entry cycle.
    func close() {
        state.close()
    }

    func requestClose() {
        state.close()
        onClose?()
    }

    func togglePin() {
        state.togglePin()
    }

    func setContent(_ content: TranslationPanelContent) {
        state.setContent(content)
        onLayoutChange?()
    }

    func setWidth(_ width: CGFloat) {
        state.setWidth(width)
        onLayoutChange?()
    }

    /// Records a user-driven window resize without scheduling another resize.
    func recordResizedWidth(_ width: CGFloat) {
        state.setWidth(width)
    }

    func setProviderLabel(_ label: String?) {
        state.setProviderLabel(label)
        onLayoutChange?()
    }

    func retry() {
        guard canRetry else { return }
        onRetry?()
    }

    func copyResults() {
        guard let text = state.content.copyText, let onCopy else { return }
        onCopy(text)
    }

    func send(_ command: PanelKeyboardCommand) {
        let outcome = state.handle(command)
        switch outcome {
        case .none:
            break
        case .close:
            onClose?()
        case .retry:
            retry()
        }
    }

    func adjustFontScale(up: Bool) {
        if up {
            state.increaseFontScale()
        } else {
            state.decreaseFontScale()
        }
        onLayoutChange?()
    }
}
