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
    private let providers = ProviderPresets.firstRun()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Configured providers")
                    .font(.headline)
                Text("Provider editing, API keys and model selection are P1. This list is read-only and never contacts a provider.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(providers, id: \.id) { provider in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(provider.name).font(.body.bold())
                            Spacer()
                            Text(provider.isEnabled ? "Enabled" : "Disabled")
                                .font(.caption.bold())
                                .foregroundColor(provider.isEnabled ? .green : .secondary)
                        }
                        Text(provider.baseURL?.absoluteString ?? "Built-in / no endpoint")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        Text("Model: \(provider.model ?? "not selected")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
                }

                Text("Remote providers and credentials are intentionally absent from this build.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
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
