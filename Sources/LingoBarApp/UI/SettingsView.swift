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
                .tabItem { Label("General", systemImage: "gearshape") }
            ProvidersSettingsView(model: model)
                .tabItem { Label("Providers", systemImage: "cpu") }
            ShortcutsSettingsView(model: model)
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            OCRSettingsView(model: model)
                .tabItem { Label("OCR", systemImage: "text.viewfinder") }
            PermissionsSettingsView(model: model)
                .tabItem { Label("Permissions", systemImage: "lock.shield") }
            DiagnosticsSettingsView(model: model)
                .tabItem { Label("Diagnostics", systemImage: "doc.text.magnifyingglass") }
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
                SettingsSection("Languages") {
                    Picker("Source", selection: sourceBinding) {
                        Text("Automatic").tag(Optional<Locale.Language>.none)
                        Text("English").tag(Optional(Locale.Language(identifier: "en")))
                        Text("Simplified Chinese").tag(Optional(Locale.Language(identifier: "zh-Hans")))
                        Text("Japanese").tag(Optional(Locale.Language(identifier: "ja")))
                    }
                    Picker("Target", selection: targetBinding) {
                        Text("English").tag(Locale.Language(identifier: "en"))
                        Text("Simplified Chinese").tag(Locale.Language(identifier: "zh-Hans"))
                        Text("Japanese").tag(Locale.Language(identifier: "ja"))
                    }
                }

                SettingsSection("Application behavior") {
                    Toggle("Automatically copy OCR results", isOn: binding(\.ocrAutoCopyEnabled))
                    Toggle("Allow clipboard fallback for selection capture", isOn: binding(\.clipboardFallbackEnabled))
                    Toggle("Save translation history", isOn: binding(\.historyEnabled))
                        .disabled(true)
                    Text("History is a P1 feature; this toggle is shown disabled and does not create a database or write text.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                SettingsSection("Menu bar") {
                    LabeledContent("Status item") { Text("Always available in this build") }
                    Text("The menu bar item provides Settings and Quit. Translation and OCR commands remain disabled until their app pipelines are wired.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = model.saveError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                HStack {
                    Button("Restore Defaults") { model.restoreDefaults() }
                    Spacer()
                    Button("Save") { model.persist() }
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
                Text("Providers")
                    .font(.headline)
                Text("API keys are stored only in Keychain. Configuration, model IDs and endpoints are stored without secrets. Nothing here contacts a provider until you press Refresh or Test.")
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
                            Text("Default").font(.caption.bold()).foregroundStyle(.blue)
                        } else {
                            Button("Set Default") { model.setDefaultProviderID(provider.id) }
                                .font(.caption)
                        }
                    }
                    Text(provider.isEnabled ? "Enabled" : "Disabled")
                        .font(.caption.bold())
                        .foregroundStyle(provider.isEnabled ? .green : .secondary)
                }

                TextField("Endpoint", text: baseURLBinding)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())

                if isAlibaba {
                    HStack {
                        Picker("Region", selection: alibabaRegionBinding) {
                            ForEach(AlibabaModelStudioRegion.allCases, id: \.self) { region in
                                Text(region.displayName).tag(region)
                            }
                        }
                        .frame(maxWidth: 240)
                        TextField("Workspace ID (optional)", text: workspaceBinding)
                            .textFieldStyle(.roundedBorder)
                    }
                    Text("Endpoint and API key must be from the same region. Beijing uses cn-beijing.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if isCommandCode {
                    Picker("API format", selection: commandCodeFormatBinding) {
                        ForEach(ProviderAPIFormat.allCases, id: \.self) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .frame(maxWidth: 260)
                    Text("Automatic selects Messages for Claude/Anthropic models and Chat Completions for the rest. Unknown metadata is rejected, never silently downgraded.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    if model.isAPIKeyVisible(provider.id) {
                        TextField("API key", text: apiKeyDraftBinding)
                            .textFieldStyle(.roundedBorder)
                    } else {
                        SecureField("API key", text: apiKeyDraftBinding)
                            .textFieldStyle(.roundedBorder)
                    }
                    Button(model.isAPIKeyVisible(provider.id) ? "Hide" : "Show") {
                        model.toggleAPIKeyVisibility(provider.id)
                    }
                    Button("Save Key") { model.saveAPIKey(provider.id) }
                        .disabled((model.apiKeyDrafts[provider.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Remove Key") { model.removeAPIKey(provider.id) }
                        .disabled(!model.hasAPIKey(for: provider.id))
                }
                Text(model.hasAPIKey(for: provider.id) ? "A key is stored in Keychain." : "No key stored. Remote calls will fail with a typed credential error.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                HStack {
                    TextField("Model ID", text: modelBinding)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                    Button("Refresh") {
                        Task { await model.refreshModels(for: provider.id) }
                    }
                    .disabled(model.busyProviderID == provider.id)
                    Button("Test") {
                        Task { await model.testConnection(for: provider.id) }
                    }
                    .disabled(model.busyProviderID == provider.id)
                }

                if let models = model.providerModels[provider.id], !models.isEmpty {
                    Picker("Available models", selection: modelPickerBinding) {
                        Text("Manual / not selected").tag("")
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
                Text("Default global shortcuts")
                    .font(.headline)
                Text("These are configuration defaults. No shortcut is registered by opening Settings; shortcut editing is P1.")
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
        case .selectionTranslation: return "Translate Selection"
        case .inputTranslation: return "Translate Input"
        case .screenshotTranslation: return "Translate Screenshot"
        case .screenshotOCR: return "Screenshot OCR"
        case .silentScreenshotOCR: return "Silent Screenshot OCR"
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
                SettingsSection("Results") {
                    Toggle(
                        "Automatically copy recognized text",
                        isOn: Binding(
                            get: { model.settings.ocrAutoCopyEnabled },
                            set: { model.update(\.ocrAutoCopyEnabled, $0) }
                        )
                    )
                    Text("When enabled, OCR copies the selected display mode to the clipboard. Paragraph and Raw modes are chosen per result window.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                SettingsSection("Accuracy") {
                    Text("Vision OCR runs locally. Paragraph grouping is a post-processing step; raw recognition text is preserved and never silently corrected.")
                        .font(.callout)
                    Text("Offline language assets are provided by macOS. No screenshot or recognized text is uploaded.")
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
                    Text("System permissions")
                        .font(.headline)
                    Spacer()
                    Button("Refresh") { model.refreshPermissions() }
                }
                Text("LingoBar checks status only. It never requests permission or shows a system prompt from this window.")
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
                        Button("Open System Settings…") {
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
        case .authorized: return "Authorized"
        case .denied: return "Not authorized"
        case .notDetermined: return "Not determined"
        case .unknown: return "Unknown"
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
                Text("Diagnostics")
                    .font(.headline)
                Spacer()
                Button("Refresh") { model.refreshLogs() }
                Button("Clear") { model.clearLogs() }
                    .disabled(model.filteredLogEntries.isEmpty)
            }

            LogView(
                query: $model.logQuery,
                entries: model.filteredLogEntries,
                onExport: { model.requestLogExport() },
                onClear: { model.clearLogs() }
            )

            HStack(spacing: 14) {
                Text("Version \(LingoBarCore.marketingVersion) (\(LingoBarCore.buildVersion))")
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
