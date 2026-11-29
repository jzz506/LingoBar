import AppKit
import CoreKit
import Foundation
import TranslationKit

/// Settings window state. Persistence is delegated to the single
/// `SettingsStoring` boundary; provider secrets go only to Keychain.
@MainActor
public final class SettingsModel: ObservableObject {
    @Published public private(set) var settings: AppSettings
    @Published public private(set) var permissionStates: [PermissionState]
    @Published public private(set) var logRevision = 0
    @Published public var logQuery = LogQuery()
    @Published public private(set) var saveError: String?

    // Provider settings state. Drafts exist only in memory and are cleared after
    // a successful save; they are never written to UserDefaults or logs.
    @Published public var apiKeyDrafts: [String: String] = [:]
    @Published public private(set) var visibleAPIKeys: Set<String> = []
    @Published public private(set) var providerModels: [String: [ProviderModelDescriptor]] = [:]
    @Published public private(set) var providerStatus: [String: String] = [:]
    @Published public private(set) var busyProviderID: String?

    public var onExportLogs: (([LogEntry]) -> Void)?
    public var onProviderConfigurationsChanged: (([ProviderConfig], String?) -> Void)?

    private let store: any SettingsStoring
    private let permissions: PermissionCenter
    private let logs: LogBuffer
    private let catalog: any ProviderCatalogProviding
    private let credentials: any ProviderCredentialEditing

    public init(
        store: any SettingsStoring = UserDefaultsSettingsStore(),
        permissions: PermissionCenter = PermissionCenter(),
        logs: LogBuffer = .shared,
        catalog: any ProviderCatalogProviding = DefaultProviderCatalogService(),
        credentials: any ProviderCredentialEditing = KeychainProviderCredentialStore()
    ) {
        self.store = store
        self.permissions = permissions
        self.logs = logs
        self.catalog = catalog
        self.credentials = credentials
        self.settings = store.load()
        self.permissionStates = permissions.states()
    }

    public func update<T>(_ keyPath: WritableKeyPath<AppSettings, T>, _ value: T) {
        settings[keyPath: keyPath] = value
        persist()
    }

    public func restoreDefaults() {
        settings = .defaults
        persist()
        providerModels = [:]
        providerStatus = [:]
        apiKeyDrafts = [:]
    }

    public func persist() {
        do {
            try store.save(settings)
            saveError = nil
        } catch {
            saveError = L10n.settingsSaveFailed
        }
    }

    public func refreshPermissions() {
        permissionStates = permissions.states()
    }

    public func refreshLogs() {
        logRevision &+= 1
    }

    public var filteredLogEntries: [LogEntry] {
        _ = logRevision
        return logs.entries(matching: logQuery)
    }

    public var allLogEntries: [LogEntry] {
        logs.allEntries()
    }

    public func clearLogs() {
        logs.clear()
        refreshLogs()
    }

    public func requestLogExport() {
        let entries = filteredLogEntries
        guard !entries.isEmpty else { return }
        onExportLogs?(entries)
    }

    public func openPermissionSettings(_ kind: PermissionKind) {
        guard kind != .automation, let url = kind.settingsURL else { return }
        permissions.markUserOpenedSettings(for: kind)
        NSWorkspace.shared.open(url)
        refreshPermissions()
    }

    // MARK: - Providers

    public var providerConfigurations: [ProviderConfig] {
        settings.providerConfigurations
    }

    public func provider(id: String) -> ProviderConfig? {
        settings.providerConfigurations.first { $0.id == id }
    }

    public func setProviderEnabled(_ id: String, _ enabled: Bool) {
        mutateProvider(id) { $0.isEnabled = enabled }
    }

    public func setDefaultProviderID(_ id: String?) {
        guard let id, let provider = provider(id: id), provider.isEnabled else {
            settings.defaultProviderID = nil
            persistAndNotify()
            return
        }
        settings.defaultProviderID = id
        persistAndNotify()
    }

    public func setProviderModel(
        _ id: String,
        model: String,
        displayName: String? = nil,
        apiFormat: ProviderAPIFormat? = nil,
        supportedEndpoints: [String] = []
    ) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        mutateProvider(id) { provider in
            provider.model = trimmed.isEmpty ? nil : trimmed
            if let displayName, !displayName.isEmpty {
                provider.options["modelDisplayName"] = displayName
            } else {
                provider.options.removeValue(forKey: "modelDisplayName")
            }
            if let apiFormat {
                provider.options["apiFormat"] = apiFormat.rawValue
            }
            if supportedEndpoints.isEmpty {
                provider.options.removeValue(forKey: "supportedEndpoints")
            } else {
                provider.options["supportedEndpoints"] = supportedEndpoints.joined(separator: ",")
            }
        }
    }

    public func modelDisplayName(for id: String) -> String? {
        provider(id: id)?.options["modelDisplayName"]
    }

    public func setProviderBaseURL(_ id: String, value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            mutateProvider(id) { $0.baseURL = nil }
            return
        }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || (scheme == "http" && Self.isLoopback(url)),
              url.user == nil,
              url.password == nil,
              !Self.hasCredentialQuery(url) else {
            providerStatus[id] = L10n.endpointRejected
            return
        }
        mutateProvider(id) { $0.baseURL = url }
    }

    public func setProviderOption(_ id: String, key: String, value: String) {
        mutateProvider(id) { $0.options[key] = value }
    }

    public func applyAlibabaRegion(
        providerID: String,
        region: AlibabaModelStudioRegion,
        workspaceID: String
    ) {
        let workspace = workspaceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = region.baseURL(workspaceID: workspace) else {
            providerStatus[providerID] = L10n.tokyoNeedsWorkspace
            return
        }
        mutateProvider(providerID) { provider in
            provider.baseURL = baseURL
            provider.options["region"] = region.rawValue
            provider.options["workspaceID"] = workspace
        }
        providerStatus[providerID] = L10n.endpointUpdated
    }

    public func alibabaRegion(for provider: ProviderConfig) -> AlibabaModelStudioRegion {
        guard let raw = provider.options["region"],
              let region = AlibabaModelStudioRegion(rawValue: raw) else {
            return .singapore
        }
        return region
    }

    public func workspaceID(for provider: ProviderConfig) -> String {
        provider.options["workspaceID"] ?? ""
    }

    public func commandCodeFormat(for provider: ProviderConfig) -> ProviderAPIFormat {
        guard let raw = provider.options["apiFormat"],
              let format = ProviderAPIFormat(rawValue: raw) else {
            return .automatic
        }
        return format
    }

    public func hasAPIKey(for id: String) -> Bool {
        (try? credentials.apiKey(for: id))?.isEmpty == false
    }

    public func isAPIKeyVisible(_ id: String) -> Bool {
        visibleAPIKeys.contains(id)
    }

    public func toggleAPIKeyVisibility(_ id: String) {
        if visibleAPIKeys.contains(id) {
            visibleAPIKeys.remove(id)
        } else {
            visibleAPIKeys.insert(id)
        }
    }

    public func saveAPIKey(_ id: String) {
        let key = (apiKeyDrafts[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            providerStatus[id] = L10n.enterAPIKey
            return
        }
        do {
            try credentials.setAPIKey(key, for: id)
            apiKeyDrafts[id] = ""
            providerStatus[id] = L10n.apiKeySaved
        } catch {
            providerStatus[id] = L10n.apiKeySaveFailed
        }
    }

    public func removeAPIKey(_ id: String) {
        do {
            try credentials.setAPIKey(nil, for: id)
            apiKeyDrafts[id] = ""
            providerStatus[id] = L10n.apiKeyRemoved
        } catch {
            providerStatus[id] = L10n.apiKeyRemoveFailed
        }
    }

    public func status(for id: String) -> String? {
        providerStatus[id]
    }

    public func refreshModels(for id: String) async {
        guard let configuration = provider(id: id) else { return }
        busyProviderID = id
        providerStatus[id] = L10n.loadingModels
        do {
            let models = try await catalog.listModels(configuration: configuration)
            providerModels[id] = models
            if let current = provider(id: id)?.model,
               !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                do {
                    let item = try ProviderModelSelectionNormalizer.resolve(
                        selection: current,
                        in: models
                    )
                    setProviderModel(
                        id,
                        model: item.id,
                        displayName: item.displayName,
                        apiFormat: item.apiFormat,
                        supportedEndpoints: item.supportedEndpoints
                    )
                    providerStatus[id] = L10n.modelsRestored(models.count)
                } catch {
                    setProviderModel(id, model: "")
                    providerStatus[id] = L10n.modelsNeedSelection(models.count)
                }
            } else {
                providerStatus[id] = L10n.modelsAvailable(models.count)
            }
        } catch {
            providerStatus[id] = Self.safeMessage(for: error)
        }
        if busyProviderID == id { busyProviderID = nil }
    }

    public func testConnection(for id: String) async {
        guard let configuration = provider(id: id) else { return }
        busyProviderID = id
        providerStatus[id] = L10n.testingConnection
        do {
            let models = try await catalog.listModels(configuration: configuration)
            providerStatus[id] = models.isEmpty
                ? L10n.connectedNoModels
                : L10n.connectedModels(models.count)
        } catch {
            providerStatus[id] = Self.safeMessage(for: error)
        }
        if busyProviderID == id { busyProviderID = nil }
    }

    // MARK: - Provider helpers

    private func mutateProvider(_ id: String, _ transform: (inout ProviderConfig) -> Void) {
        guard let index = settings.providerConfigurations.firstIndex(where: { $0.id == id }) else {
            return
        }
        transform(&settings.providerConfigurations[index])
        normalizeDefaultProvider()
        persistAndNotify()
    }

    private func normalizeDefaultProvider() {
        guard let id = settings.defaultProviderID else { return }
        guard let provider = provider(id: id), provider.isEnabled else {
            settings.defaultProviderID = nil
            return
        }
    }

    private func persistAndNotify() {
        persist()
        onProviderConfigurationsChanged?(settings.providerConfigurations, settings.defaultProviderID)
    }

    private static func safeMessage(for error: Error) -> String {
        if let catalogError = error as? ProviderCatalogError {
            return catalogError.localizedDescription
        }
        return L10n.providerUnreachable
    }

    private static func isLoopback(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }

    private static func hasCredentialQuery(_ url: URL) -> Bool {
        let forbidden = ["key", "token", "api_key", "apikey", "access_token", "authorization"]
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .contains { forbidden.contains($0.name.lowercased()) } ?? false
    }
}