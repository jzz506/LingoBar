import AppKit
import CoreKit
import Foundation
import OCRKit
import TranslationKit

/// Single composition root. It owns every long-lived App service and creates no
/// window, hotkey registration, screenshot or permission prompt at startup.
@MainActor
final class AppComposition {
    let settingsModel: SettingsModel
    let panelStore: TranslationPanelStore
    let workflow: AppWorkflowCoordinator
    let dispatcher: AppActionDispatcher
    let hotkeyManager: HotkeyManager

    private let panelController: FloatingPanelController
    private let inputController: InputTranslationPanelController
    private let selectionOverlay: AppKitSelectionOverlay
    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?

    /// Diagnostics/tests only. Launching the composition must not create any
    /// settings window; the window is created on explicit `showSettings()`.
    var hasSettingsWindow: Bool {
        settingsWindowController != nil
    }

    init(
        dependencies: AppDependencies,
        settingsModel: SettingsModel? = nil,
        panelController: FloatingPanelController? = nil,
        inputController: InputTranslationPanelController? = nil,
        selectionOverlay: AppKitSelectionOverlay? = nil
    ) {
        self.settingsModel = settingsModel ?? SettingsModel(store: dependencies.settingsStore)
        self.panelStore = dependencies.panelStore
        self.panelController = panelController ?? FloatingPanelController(store: dependencies.panelStore)
        self.inputController = inputController ?? InputTranslationPanelController()
        self.selectionOverlay = selectionOverlay ?? AppKitSelectionOverlay()
        self.workflow = AppWorkflowCoordinator(dependencies: dependencies)
        self.dispatcher = AppActionDispatcher(workflow: workflow)
        self.hotkeyManager = HotkeyManager(registrar: dependencies.hotkeyRegistrar)

        dispatcher.onSettings = { [weak self] in self?.showSettings() }
        dispatcher.onAbout = { NSApp.orderFrontStandardAboutPanel(nil) }
        dispatcher.onQuit = { NSApp.terminate(nil) }
    }

    func menuActions() -> [MenuBarCommand: () -> Void] {
        var actions: [MenuBarCommand: () -> Void] = [:]
        for command in MenuBarCommand.allCases {
            actions[command] = { [weak self] in
                self?.dispatcher.dispatch(command)
            }
        }
        return actions
    }

    func installMenuBar() {
        guard menuBarController == nil else { return }
        let controller = MenuBarController(actions: menuActions())
        controller.install()
        menuBarController = controller
    }

    func showSettings() {
        settingsModel.refreshPermissions()
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(model: settingsModel)
        }
        settingsWindowController?.show()
    }

    func refreshPermissions() {
        settingsModel.refreshPermissions()
    }

    func dispatch(_ action: AppAction) {
        dispatcher.dispatch(action)
    }

    func dispatchHotkey(_ action: HotkeyAction) {
        dispatcher.dispatch(action)
    }

    func waitForCurrentWorkflow() async {
        await workflow.waitForCurrentWorkflow()
    }

    func shutdown() {
        workflow.cancel()
        panelController.close()
        inputController.dismissInput()
        selectionOverlay.cancelSelection()
        menuBarController?.uninstall()
        menuBarController = nil
    }

    // MARK: - Production graph

    static func makeProduction() -> AppComposition {
        let settingsStore = UserDefaultsSettingsStore()
        let settingsModel = SettingsModel(store: settingsStore)

        // The Mock adapter exists for contract tests, but production must not
        // silently present fabricated translations. Seed the non-secret provider
        // list once; later user changes stay in AppSettings.
        let seeded = ProviderPresets.firstRun().map { preset -> ProviderConfig in
            var preset = preset
            if preset.id == "mock" {
                preset.isEnabled = false
            }
            return preset
        }
        if settingsModel.settings.providerConfigurations.isEmpty {
            settingsModel.update(\.providerConfigurations, seeded)
        }
        let configurations = settingsModel.settings.providerConfigurations

        let panelStore = TranslationPanelStore(
            settings: settingsModel.settings,
            content: .empty
        )
        let panel = FloatingPanelController(store: panelStore)
        let input = InputTranslationPanelController()
        let overlay = AppKitSelectionOverlay()

        let credentials = KeychainProviderCredentialStore()
        let catalog = DefaultProviderCatalogService(credentialStore: credentials)
        let registry = ProviderRegistry()
        try? registry.register(MockProvider())
        try? registry.register(LocalOpenAIProvider(service: .ollama))
        try? registry.register(LocalOpenAIProvider(service: .lmstudio))
        try? registry.register(AlibabaModelStudioProvider(credentialStore: credentials))
        try? registry.register(CommandCodeProvider(credentialStore: credentials))

        return AppComposition(
            dependencies: AppDependencies(
                settingsStore: settingsStore,
                providerRegistry: registry,
                providerConfigurations: configurations,
                selectionProvider: SelectionReader(),
                captureService: SystemScreenCaptureService(),
                ocrRecognizer: VisionOCRProvider(),
                ocrWriter: SystemOCRTextWriter(),
                panelStore: panelStore,
                panelPresenter: panel,
                inputPresenter: input,
                selectionPresenter: overlay,
                hotkeyRegistrar: NoopHotkeyRegistrar(),
                modelIdentityResolver: ProviderModelIdentityResolver(catalog: catalog)
            ),
            settingsModel: settingsModel,
            panelController: panel,
            inputController: input,
            selectionOverlay: overlay
        )
    }
}
