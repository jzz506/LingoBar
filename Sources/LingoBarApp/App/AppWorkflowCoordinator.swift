import CoreGraphics
import CoreKit
import Foundation
import OCRKit
import TranslationKit

/// App-level entry points. The menu-bar and hotkey dispatchers both route here.
enum AppAction: String, CaseIterable, Sendable {
    case selectionTranslation
    case inputTranslation
    case screenshotTranslation
    case screenshotOCR
    case silentScreenshotOCR
    case settings
    case about
    case quit

    init?(menuBarCommand: MenuBarCommand) {
        switch menuBarCommand {
        case .selectionTranslation: self = .selectionTranslation
        case .inputTranslation: self = .inputTranslation
        case .screenshotTranslation: self = .screenshotTranslation
        case .screenshotOCR: self = .screenshotOCR
        case .silentScreenshotOCR: self = .silentScreenshotOCR
        case .settings: self = .settings
        case .about: self = .about
        case .quit: self = .quit
        }
    }

    init?(hotkeyAction: HotkeyAction) {
        switch hotkeyAction {
        case .selectionTranslation: self = .selectionTranslation
        case .inputTranslation: self = .inputTranslation
        case .screenshotTranslation: self = .screenshotTranslation
        case .screenshotOCR: self = .screenshotOCR
        case .silentScreenshotOCR: self = .silentScreenshotOCR
        default: return nil
        }
    }
}

/// Owns the four product workflows. It only ever creates one translation
/// orchestrator, one OCR session/coordinator and one panel store.
@MainActor
final class AppWorkflowCoordinator {
    private let dependencies: AppDependencies
    private let orchestrator: TranslationOrchestrator
    private let ocrSession: OCRSession
    private let ocrCoordinator: OCRPanelCoordinator
    private let panelStore: TranslationPanelStore
    private let panel: any TranslationPanelPresenting

    private enum LastWorkflow {
        case selection
        case input(String)
        case screenshotTranslation
        case screenshotOCR(silent: Bool)
    }

    private var activeTask: Task<Void, Never>?
    private var generation = UUID()
    private var lastWorkflow: LastWorkflow?

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        self.panelStore = dependencies.panelStore
        self.panel = dependencies.panelPresenter
        self.orchestrator = TranslationOrchestrator(registry: dependencies.providerRegistry)
        self.ocrSession = OCRSession(
            provider: dependencies.ocrRecognizer,
            writer: dependencies.ocrWriter
        )
        self.ocrCoordinator = OCRPanelCoordinator(
            store: dependencies.panelStore,
            session: ocrSession
        )
        installPanelCallbacks()
    }

    // MARK: - Public entry points

    func startSelectionTranslation() {
        lastWorkflow = .selection
        start { [weak self] in
            guard let self else { return }
            do {
                let text = try self.dependencies.selectionProvider.readSelection()
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else {
                    self.showError(
                        summary: L10n.noTextSelected,
                        detail: L10n.noTextSelectedDetail
                    )
                    return
                }
                await self.translate(text, providerSuffix: nil)
            } catch {
                self.showSelectionError(error)
            }
        }
    }

    func startInputTranslation() {
        dependencies.inputPresenter.presentInput(
            prefill: "",
            onSubmit: { [weak self] text in
                self?.submitInput(text)
            },
            onCancel: {}
        )
    }

    /// The real input panel calls this after trimming and closing itself. Tests
    /// call it directly so they exercise the same App-level request path.
    func submitInput(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            showError(
                summary: L10n.nothingToTranslate,
                detail: L10n.nothingToTranslateDetail,
                retryable: false
            )
            return
        }
        lastWorkflow = .input(text)
        start { [weak self] in
            guard let self else { return }
            await self.translate(text, providerSuffix: nil)
        }
    }

    func startScreenshotTranslation() {
        lastWorkflow = .screenshotTranslation
        start { [weak self] in
            guard let self else { return }
            guard let selection = await self.dependencies.selectionPresenter.selectRegion() else {
                return
            }
            await self.translateScreenshot(selection)
        }
    }

    func startScreenshotOCR(silent: Bool) {
        lastWorkflow = .screenshotOCR(silent: silent)
        start { [weak self] in
            guard let self else { return }
            guard let selection = await self.dependencies.selectionPresenter.selectRegion() else {
                return
            }
            await self.recognizeScreenshot(selection, silent: silent)
        }
    }

    func retryLastOperation() {
        switch lastWorkflow {
        case .selection:
            startSelectionTranslation()
        case let .input(text):
            submitInput(text)
        case .screenshotTranslation:
            startScreenshotTranslation()
        case let .screenshotOCR(silent):
            startScreenshotOCR(silent: silent)
        case nil:
            break
        }
    }

    func cancel() {
        generation = UUID()
        activeTask?.cancel()
        activeTask = nil
        dependencies.selectionPresenter.cancelSelection()
        dependencies.inputPresenter.dismissInput()
        panel.close()
    }

    /// Await the currently scheduled workflow. App-level tests use this instead
    /// of sleeping; production callers do not need it.
    func waitForCurrentWorkflow() async {
        let task = activeTask
        await task?.value
    }

    var isWorking: Bool {
        activeTask != nil
    }

    func processHotkey(_ action: HotkeyAction) {
        guard let appAction = AppAction(hotkeyAction: action) else { return }
        dispatch(appAction)
    }

    func dispatch(_ action: AppAction) {
        switch action {
        case .selectionTranslation:
            startSelectionTranslation()
        case .inputTranslation:
            startInputTranslation()
        case .screenshotTranslation:
            startScreenshotTranslation()
        case .screenshotOCR:
            startScreenshotOCR(silent: false)
        case .silentScreenshotOCR:
            startScreenshotOCR(silent: true)
        case .settings, .about, .quit:
            break
        }
    }

    // MARK: - Workflows

    private func translateScreenshot(_ selection: ScreenSelection) async {
        do {
            let captured = try await dependencies.captureService.capture(
                screen: selection.screen,
                pixelRect: selection.pixelRect
            )
            let result = try await dependencies.ocrRecognizer.recognize(
                image: captured.image,
                orientation: .up
            )
            let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                showError(
                    summary: L10n.noTextRecognizedTitle,
                    detail: L10n.noTextRecognizedDetail
                )
                return
            }
            await translate(text, providerSuffix: " · OCR")
        } catch {
            showError(
                summary: L10n.screenshotTranslationFailed,
                detail: Self.safeDescription(of: error)
            )
        }
    }

    private func recognizeScreenshot(_ selection: ScreenSelection, silent: Bool) async {
        do {
            let captured = try await dependencies.captureService.capture(
                screen: selection.screen,
                pixelRect: selection.pixelRect
            )
            await ocrCoordinator.recognize(image: captured.image)
            if Task.isCancelled {
                panel.close()
                return
            }

            if !silent || ocrFailure != nil {
                panel.show()
            }
        } catch {
            showError(
                summary: L10n.screenshotOCRFailed,
                detail: Self.safeDescription(of: error)
            )
        }
    }

    private func translate(_ text: String, providerSuffix: String?) async {
        var settings = dependencies.settingsStore.load()
        let configured = settings.providerConfigurations.isEmpty
            ? dependencies.providerConfigurations
            : settings.providerConfigurations
        var enabled = configured.filter(\.isEnabled)
        // An explicit default routes to one provider. Without one, the existing
        // parallel strategy remains unchanged.
        if let defaultID = settings.defaultProviderID,
           let preferred = enabled.first(where: { $0.id == defaultID }) {
            enabled = [preferred]
        }
        guard !enabled.isEmpty else {
            showError(
                summary: L10n.noProviderEnabled,
                detail: L10n.noProviderEnabledDetail
            )
            return
        }

        panelStore.setOCRCopyFeedback(nil)
        panelStore.setProviderLabel(
            enabled.map(\.name).joined(separator: " · ") + (providerSuffix ?? "")
        )
        panelStore.setContent(.loading)
        panel.show()

        // A legacy configuration can contain a display name in `model`. Do not
        // send any request until the catalog has mapped it to a unique API ID.
        if let resolver = dependencies.modelIdentityResolver {
            do {
                var resolved: [ProviderConfig] = []
                resolved.reserveCapacity(enabled.count)
                for configuration in enabled {
                    resolved.append(try await resolver.resolve(configuration))
                }
                if resolved != enabled {
                    enabled = resolved
                    if !settings.providerConfigurations.isEmpty {
                        var updated = settings.providerConfigurations
                        let byID = Dictionary(uniqueKeysWithValues: resolved.map { ($0.id, $0) })
                        for index in updated.indices {
                            if let replacement = byID[updated[index].id] {
                                updated[index] = replacement
                            }
                        }
                        settings.providerConfigurations = updated
                        try? dependencies.settingsStore.save(settings)
                    }
                }
            } catch {
                showError(
                    summary: L10n.modelSelectionNeedsAttention,
                    detail: Self.safeDescription(of: error),
                    retryable: false
                )
                return
            }
        }

        let initialLabels = enabled.map { provider -> String in
            if enabled.count == 1,
               let modelName = provider.options["modelDisplayName"],
               !modelName.isEmpty {
                return "\(provider.name) · \(modelName)"
            }
            return provider.name
        }
        let initialLabel = initialLabels.joined(separator: " · ") + (providerSuffix ?? "")
        panelStore.setProviderLabel(initialLabel)
        panelStore.show()

        let request = TranslationRequest(
            text: text,
            source: settings.sourceLanguage,
            target: settings.targetLanguage,
            format: .plain
        )

        do {
            let result = try await orchestrator.translate(request, providers: enabled)
            if Task.isCancelled {
                panelStore.close()
                return
            }
            guard !result.successfulResults.isEmpty else {
                let detail = result.failures.first?.error?.localizedDescription
                showError(
                    summary: L10n.translationFailed,
                    detail: detail,
                    retryable: true
                )
                return
            }

            panelStore.setContent(.results(result.successfulResults))
            panelStore.setProviderLabel(initialLabel)
            panel.show()
        } catch is CancellationError {
            panel.close()
        } catch let error as OrchestrationError {
            showError(
                summary: L10n.translationFailed,
                detail: Self.safeDescription(of: error)
            )
        } catch {
            showError(
                summary: L10n.translationFailed,
                detail: Self.safeDescription(of: error)
            )
        }
    }

    // MARK: - Helpers

    private var ocrFailure: TranslationPanelFailure? {
        guard case let .ocr(content) = panelStore.state.content else { return nil }
        return content.failure
    }

    private func installPanelCallbacks() {
        panelStore.onClose = { [weak self] in
            self?.panel.close()
        }
        panelStore.onRetry = { [weak self] in
            self?.retryLastOperation()
        }
        panelStore.onCopy = { [weak self] text in
            guard let self else { return }
            Task { @MainActor in
                if case .ocr = self.panelStore.state.content {
                    _ = await self.ocrCoordinator.copyCurrent()
                } else {
                    do {
                        try await self.dependencies.ocrWriter.write(text)
                        self.panelStore.setOCRCopyFeedback(L10n.copiedToClipboard)
                    } catch {
                        self.panelStore.setOCRCopyFeedback(L10n.copyFailed)
                    }
                }
            }
        }
    }

    private func start(_ operation: @escaping @MainActor () async -> Void) {
        activeTask?.cancel()
        generation = UUID()
        let runningGeneration = generation
        activeTask = Task { @MainActor in
            await operation()
            if self.generation == runningGeneration {
                self.activeTask = nil
            }
        }
    }

    private func showSelectionError(_ error: Error) {
        guard let selectionError = error as? SelectionCaptureError else {
            showError(
                summary: L10n.selectionCaptureFailed,
                detail: Self.safeDescription(of: error)
            )
            return
        }
        Log.app.info("workflow.selection result=failed kind=\(selectionError.diagnosticLabel)")
        switch selectionError {
        case .permissionDenied:
            showError(
                summary: L10n.accessibilityRequired,
                detail: L10n.accessibilityRequiredDetail,
                retryable: false
            )
        case .noSelection:
            showError(
                summary: L10n.noTextSelected,
                detail: L10n.noSelection
            )
        case .timeout:
            showError(
                summary: L10n.selectionTimeout,
                detail: L10n.selectionTimedOut
            )
        case .unsupportedApplication:
            showError(
                summary: L10n.selectionUnsupportedApplication,
                detail: L10n.selectionUnsupportedApplicationDetail
            )
        case .focusChanged:
            showError(
                summary: L10n.selectionFocusChanged,
                detail: L10n.frontmostChanged
            )
        case .clipboardFallbackDisabled:
            showError(
                summary: L10n.selectionCaptureFailed,
                detail: L10n.clipboardFallbackDisabled,
                retryable: false
            )
        case .accessibilityFailure, .secureInput, .clipboardSnapshotUnavailable,
             .clipboardReadFailed, .concurrentClipboardModification,
             .copyCommandFailed, .clipboardRestoreFailed:
            showError(
                summary: L10n.selectionCaptureFailed,
                detail: Self.safeDescription(of: selectionError)
            )
        }
    }

    private func showError(
        summary: String,
        detail: String?,
        retryable: Bool = true
    ) {
        guard !Task.isCancelled else { return }
        panelStore.setContent(
            .error(TranslationPanelFailure(
                summary: summary,
                detail: detail,
                isRetryable: retryable
            ))
        )
        panel.show()
    }

    private static func safeDescription(of error: Error) -> String {
        if let localized = (error as? LocalizedError)?.errorDescription {
            return localized
        }
        return L10n.operationFailed
    }
}

/// App-level action dispatcher used by both the menu bar and global hotkeys.
@MainActor
final class AppActionDispatcher {
    private let workflow: AppWorkflowCoordinator
    var onSettings: (() -> Void)?
    var onAbout: (() -> Void)?
    var onQuit: (() -> Void)?

    init(workflow: AppWorkflowCoordinator) {
        self.workflow = workflow
    }

    func dispatch(_ action: AppAction) {
        switch action {
        case .selectionTranslation, .inputTranslation, .screenshotTranslation,
             .screenshotOCR, .silentScreenshotOCR:
            workflow.dispatch(action)
        case .settings:
            onSettings?()
        case .about:
            onAbout?()
        case .quit:
            onQuit?()
        }
    }

    func dispatch(_ command: MenuBarCommand) {
        guard let action = AppAction(menuBarCommand: command) else { return }
        dispatch(action)
    }

    func dispatch(_ hotkey: HotkeyAction) {
        guard let action = AppAction(hotkeyAction: hotkey) else { return }
        dispatch(action)
    }
}
