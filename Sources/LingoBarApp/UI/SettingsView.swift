import CoreKit
import SwiftUI
import TranslationKit

/// Native SwiftUI settings window. Every control maps to an existing P0
/// capability or is shown read-only with an explicit later-phase label.
public struct SettingsView: View {
    @ObservedObject private var model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        TabView {
            GeneralSettingsView(model: model)
                .tabItem { Label(L10n.tabGeneral, systemImage: "gearshape") }
            ProvidersSettingsView(model: model)
                .tabItem { Label(L10n.tabProviders, systemImage: "cpu") }
            ShortcutsSettingsView(model: model)
                .tabItem { Label(L10n.tabShortcuts, systemImage: "keyboard") }
            OCRSettingsView(model: model)
                .tabItem { Label(L10n.tabOCR, systemImage: "text.viewfinder") }
            PermissionsSettingsView(model: model)
                .tabItem { Label(L10n.tabPermissions, systemImage: "lock.shield") }
            DiagnosticsSettingsView(model: model)
                .tabItem { Label(L10n.tabDiagnostics, systemImage: "doc.text.magnifyingglass") }
        }
        .padding(14)
        .frame(minWidth: 620, minHeight: 500)
    }
}

// MARK: - General

private struct GeneralSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SettingsSection(L10n.languages) {
                    Picker(L10n.sourceLanguage, selection: sourceBinding) {
                        Text(L10n.autoDetect).tag(Optional<Locale.Language>.none)
                        Text(L10n.english).tag(Optional(Locale.Language(identifier: "en")))
                        Text(L10n.simplifiedChinese).tag(Optional(Locale.Language(identifier: "zh-Hans")))
                        Text(L10n.japanese).tag(Optional(Locale.Language(identifier: "ja")))
                    }
                    Picker(L10n.targetLanguage, selection: targetBinding) {
                        Text(L10n.english).tag(Locale.Language(identifier: "en"))
                        Text(L10n.simplifiedChinese).tag(Locale.Language(identifier: "zh-Hans"))
                        Text(L10n.japanese).tag(Locale.Language(identifier: "ja"))
                    }
                }

                SettingsSection(L10n.applicationBehavior) {
                    Toggle(L10n.autoCopyOCR, isOn: binding(\.ocrAutoCopyEnabled))
                    Toggle(L10n.allowClipboardFallback, isOn: binding(\.clipboardFallbackEnabled))
                    Toggle(L10n.saveTranslationHistory, isOn: binding(\.historyEnabled))
                        .disabled(true)
                    Text(L10n.historyP1)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                SettingsSection(L10n.menuBar) {
                    LabeledContent(L10n.statusItem) { Text(L10n.alwaysAvailable) }
                    Text(L10n.menuBarDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = model.saveError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                HStack {
                    Button(L10n.restoreDefaults) { model.restoreDefaults() }
                    Spacer()
                    Button(L10n.save) { model.persist() }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var sourceBinding: Binding<Locale.Language?> {
        Binding(
            get: { model.settings.sourceLanguage },
            set: { model.update(\.sourceLanguage, $0) }
        )
    }

    private var targetBinding: Binding<Locale.Language> {
        Binding(
            get: { model.settings.targetLanguage },
            set: { model.update(\.targetLanguage, $0) }
        )
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { model.update(keyPath, $0) }
        )
    }
}

// MARK: - Providers

private struct ProvidersSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.tabProviders)
                    .font(.headline)
                Text(L10n.providersIntro)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(model.providerConfigurations) { provider in
                    ProviderSettingsCard(model: model, providerID: provider.id)
                }

                if let error = model.saveError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

private struct ProviderSettingsCard: View {
    @ObservedObject var model: SettingsModel
    let providerID: String

    private var provider: ProviderConfig? { model.provider(id: providerID) }
    private var isAlibaba: Bool { provider?.options["providerType"] == AlibabaModelStudioProvider.providerID }
    private var isCommandCode: Bool { provider?.options["providerType"] == CommandCodeProvider.providerID }
    private var isDefault: Bool { model.providerConfigurations.contains { $0.id == providerID } && model.settings.defaultProviderID == providerID }

    var body: some View {
        if let provider {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Toggle("", isOn: enabledBinding).labelsHidden()
                    Text(provider.name).font(.body.bold())
                    Spacer()
                    if provider.isEnabled {
                        if isDefault {
                            Text(L10n.defaultLabel).font(.caption.bold()).foregroundStyle(.blue)
                        } else {
                            Button(L10n.setDefault) { model.setDefaultProviderID(provider.id) }
                                .font(.caption)
                        }
                    }
                    Text(provider.isEnabled ? L10n.enabled : L10n.disabled)
                        .font(.caption.bold())
                        .foregroundStyle(provider.isEnabled ? .green : .secondary)
                }

                TextField(L10n.endpoint, text: baseURLBinding)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())

                if isAlibaba {
                    HStack {
                        Picker(L10n.region, selection: alibabaRegionBinding) {
                            ForEach(AlibabaModelStudioRegion.allCases, id: \.self) { region in
                                Text(region.displayName).tag(region)
                            }
                        }
                        .frame(maxWidth: 240)
                        TextField(L10n.workspaceID, text: workspaceBinding)
                            .textFieldStyle(.roundedBorder)
                    }
                    Text(L10n.alibabaRegionHelp)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if isCommandCode {
                    Picker(L10n.apiFormat, selection: commandCodeFormatBinding) {
                        ForEach(ProviderAPIFormat.allCases, id: \.self) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .frame(maxWidth: 260)
                    Text(L10n.commandCodeFormatHelp)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    if model.isAPIKeyVisible(provider.id) {
                        TextField(L10n.apiKey, text: apiKeyDraftBinding)
                            .textFieldStyle(.roundedBorder)
                    } else {
                        SecureField(L10n.apiKey, text: apiKeyDraftBinding)
                            .textFieldStyle(.roundedBorder)
                    }
                    Button(model.isAPIKeyVisible(provider.id) ? L10n.hide : L10n.show) {
                        model.toggleAPIKeyVisibility(provider.id)
                    }
                    Button(L10n.saveKey) { model.saveAPIKey(provider.id) }
                        .disabled((model.apiKeyDrafts[provider.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button(L10n.removeKey) { model.removeAPIKey(provider.id) }
                        .disabled(!model.hasAPIKey(for: provider.id))
                }
                Text(model.hasAPIKey(for: provider.id) ? L10n.keyStored : L10n.keyMissing)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                HStack {
                    TextField(L10n.modelID, text: modelBinding)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                    Button(L10n.refresh) {
                        Task { await model.refreshModels(for: provider.id) }
                    }
                    .disabled(model.busyProviderID == provider.id)
                    Button(L10n.test) {
                        Task { await model.testConnection(for: provider.id) }
                    }
                    .disabled(model.busyProviderID == provider.id)
                }

                if let models = model.providerModels[provider.id], !models.isEmpty {
                    Picker(L10n.availableModels, selection: modelPickerBinding) {
                        Text(L10n.manualNotSelected).tag("")
                        ForEach(models) { item in
                            Text(item.displayName).tag(item.id)
                        }
                    }
                    .frame(maxWidth: 420)
                }

                if let status = model.status(for: provider.id) {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(get: { provider?.isEnabled ?? false },
                set: { model.setProviderEnabled(providerID, $0) })
    }

    private var baseURLBinding: Binding<String> {
        Binding(get: { provider?.baseURL?.absoluteString ?? "" },
                set: { model.setProviderBaseURL(providerID, value: $0) })
    }

    private var modelBinding: Binding<String> {
        Binding(get: { provider?.model ?? "" },
                set: { model.setProviderModel(providerID, model: $0) })
    }

    private var modelPickerBinding: Binding<String> {
        Binding(
            get: { provider?.model ?? "" },
            set: { value in
                if let item = model.providerModels[providerID]?.first(where: { $0.id == value }) {
                    model.setProviderModel(
                        providerID,
                        model: item.id,
                        displayName: item.displayName,
                        apiFormat: item.apiFormat,
                        supportedEndpoints: item.supportedEndpoints
                    )
                } else {
                    model.setProviderModel(providerID, model: value)
                }
            }
        )
    }

    private var apiKeyDraftBinding: Binding<String> {
        Binding(get: { model.apiKeyDrafts[providerID] ?? "" },
                set: { model.apiKeyDrafts[providerID] = $0 })
    }

    private var alibabaRegionBinding: Binding<AlibabaModelStudioRegion> {
        Binding(get: { provider.map(model.alibabaRegion(for:)) ?? .singapore },
                set: { region in
                    model.applyAlibabaRegion(
                        providerID: providerID,
                        region: region,
                        workspaceID: provider.map(model.workspaceID(for:)) ?? ""
                    )
                })
    }

    private var workspaceBinding: Binding<String> {
        Binding(get: { provider.map(model.workspaceID(for:)) ?? "" },
                set: { workspace in
                    model.applyAlibabaRegion(
                        providerID: providerID,
                        region: provider.map(model.alibabaRegion(for:)) ?? .singapore,
                        workspaceID: workspace
                    )
                })
    }

    private var commandCodeFormatBinding: Binding<ProviderAPIFormat> {
        Binding(get: { provider.map(model.commandCodeFormat(for:)) ?? .automatic },
                set: { model.setProviderOption(providerID, key: "apiFormat", value: $0.rawValue) })
    }
}

// MARK: - Shortcuts

private struct ShortcutsSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.shortcutsTitle)
                    .font(.headline)
                Text(L10n.shortcutsIntro)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(HotkeyAction.allCases, id: \.rawValue) { action in
                    HStack {
                        Text(label(for: action))
                        Spacer()
                        Text(HotkeyAction.defaultCombos[action]?.display ?? "—")
                            .font(.body.monospaced())
                    }
                    .padding(.vertical, 4)
                    Divider()
                }

                Text(HotkeyCompatibility.macOS15OptionLetterAdvisory)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        }
    }

    private func label(for action: HotkeyAction) -> String {
        switch action {
        case .selectionTranslation: return L10n.translateSelection
        case .inputTranslation: return L10n.translateInput
        case .screenshotTranslation: return L10n.translateScreenshot
        case .screenshotOCR: return L10n.screenshotOCR
        case .silentScreenshotOCR: return L10n.silentScreenshotOCR
        default: return action.rawValue
        }
    }
}

// MARK: - OCR

private struct OCRSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SettingsSection(L10n.results) {
                    Toggle(
                        L10n.autoCopyOCR,
                        isOn: Binding(
                            get: { model.settings.ocrAutoCopyEnabled },
                            set: { model.update(\.ocrAutoCopyEnabled, $0) }
                        )
                    )
                    Text(L10n.ocrAutoCopyHelp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                SettingsSection(L10n.accuracy) {
                    Text(L10n.ocrAccuracyText)
                        .font(.callout)
                    Text(L10n.ocrOfflineText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

// MARK: - Permissions

private struct PermissionsSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L10n.permissionsHeading)
                        .font(.headline)
                    Spacer()
                    Button(L10n.refresh) { model.refreshPermissions() }
                }
                Text(L10n.permissionsIntro)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(model.permissionStates) { state in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(state.title).font(.body.bold())
                            Spacer()
                            Text(statusLabel(state.status))
                                .font(.caption.bold())
                                .foregroundColor(statusColor(state.status))
                        }
                        Text(state.purpose)
                            .font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(state.guidance)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(state.statusDetail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(L10n.openSystemSettings) {
                            model.openPermissionSettings(state.kind)
                        }
                        .disabled(state.kind == .automation || state.settingsURL == nil)
                    }
                    .padding(10)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func statusLabel(_ status: PermissionStatus) -> String {
        switch status {
        case .authorized: return L10n.permissionAuthorized
        case .denied: return L10n.permissionDenied
        case .notDetermined: return L10n.permissionNotDetermined
        case .unknown: return L10n.permissionUnknown
        }
    }

    private func statusColor(_ status: PermissionStatus) -> Color {
        switch status {
        case .authorized: return .green
        case .denied: return .orange
        case .notDetermined, .unknown: return .secondary
        }
    }
}

// MARK: - Diagnostics

private struct DiagnosticsSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.diagnosticsTitle)
                    .font(.headline)
                Spacer()
                Button(L10n.refresh) { model.refreshLogs() }
                Button(L10n.clear) { model.clearLogs() }
                    .disabled(model.filteredLogEntries.isEmpty)
            }

            LogView(
                query: $model.logQuery,
                entries: model.filteredLogEntries,
                onExport: { model.requestLogExport() },
                onClear: { model.clearLogs() }
            )

            HStack(spacing: 14) {
                Text("\(L10n.version) \(LingoBarCore.marketingVersion) (\(LingoBarCore.buildVersion))")
                Text(LingoBarCore.bundleIdentifier)
                Text(ProcessInfo.processInfo.operatingSystemVersionString)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Shared section

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .padding(10)
            .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
