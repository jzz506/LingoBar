import CoreKit
import Foundation
import OCRKit
import TranslationKit

/// Boundaries the composition root injects. Production uses the real AppKit /
/// CoreGraphics adapters; tests replace every system-touching boundary.
@MainActor
protocol SelectionTextProviding: AnyObject {
    func readSelection() throws -> String
}

extension SelectionReader: SelectionTextProviding {}

@MainActor
protocol TranslationPanelPresenting: AnyObject {
    func show()
    func close()
}

extension FloatingPanelController: TranslationPanelPresenting {}

@MainActor
protocol InputTranslationPresenting: AnyObject {
    func presentInput(
        prefill: String,
        onSubmit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    )
    func dismissInput()
}

@MainActor
protocol SelectionRegionPresenting: AnyObject {
    func selectRegion() async -> ScreenSelection?
    func cancelSelection()
}

/// All App-level collaborators are created once by `AppComposition`. No provider,
/// panel, OCR session or hotkey manager is duplicated per request.
@MainActor
struct AppDependencies {
    let settingsStore: any SettingsStoring
    let providerRegistry: ProviderRegistry
    let providerConfigurations: [ProviderConfig]
    let selectionProvider: any SelectionTextProviding
    let captureService: any ScreenCapturing
    let ocrRecognizer: any OCRRecognizing
    let ocrWriter: any OCRTextWriting
    let panelStore: TranslationPanelStore
    let panelPresenter: any TranslationPanelPresenting
    let inputPresenter: any InputTranslationPresenting
    let selectionPresenter: any SelectionRegionPresenting
    let hotkeyRegistrar: any HotkeyRegistrar
    /// Optional so lightweight test harnesses can omit catalog access. Production
    /// always installs this to validate a persisted model ID before translation.
    var modelIdentityResolver: (any ProviderModelIdentityResolving)? = nil
}

/// Deliberately refuses registration until the app has a user-facing shortcut
/// setup flow. It exists so production construction has no Carbon side effect.
final class NoopHotkeyRegistrar: HotkeyRegistrar {
    func register(_ combo: KeyCombo, id: HotkeyID) throws -> any HotkeyRegistration {
        throw HotkeyError.registrarFailure
    }

    func unregister(_ registration: any HotkeyRegistration) throws {}
}
