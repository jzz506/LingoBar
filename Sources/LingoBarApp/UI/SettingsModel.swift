import AppKit
import CoreKit
import Foundation

/// Settings window state. Persistence is delegated to the single
/// `SettingsStoring` boundary; the model never creates a second config system.
@MainActor
public final class SettingsModel: ObservableObject {
    @Published public private(set) var settings: AppSettings
    @Published public private(set) var permissionStates: [PermissionState]
    @Published public private(set) var logRevision = 0
    @Published public var logQuery = LogQuery()
    @Published public private(set) var saveError: String?

    public var onExportLogs: (([LogEntry]) -> Void)?

    private let store: any SettingsStoring
    private let permissions: PermissionCenter
    private let logs: LogBuffer

    public init(
        store: any SettingsStoring = UserDefaultsSettingsStore(),
        permissions: PermissionCenter = PermissionCenter(),
        logs: LogBuffer = .shared
    ) {
        self.store = store
        self.permissions = permissions
        self.logs = logs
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
    }

    public func persist() {
        do {
            try store.save(settings)
            saveError = nil
        } catch {
            saveError = "Settings could not be saved."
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
        NSWorkspace.shared.open(url)
    }
}
