import ApplicationServices
import CoreGraphics
import Foundation

public enum PermissionKind: String, CaseIterable, Codable, Sendable {
    case accessibility
    case screenRecording
    case automation

    public var title: String {
        L10n.permissionTitle(self)
    }

    public var purpose: String {
        L10n.permissionPurpose(self)
    }

    public var guidance: String {
        L10n.permissionGuidance(self)
    }

    public var settingsURL: URL? {
        let suffix: String
        switch self {
        case .accessibility: suffix = "Privacy_Accessibility"
        case .screenRecording: suffix = "Privacy_ScreenCapture"
        case .automation: suffix = "Privacy_Automation"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(suffix)")
    }
}

public enum PermissionStatus: String, Codable, Sendable, Equatable {
    case unknown
    case notDetermined
    case denied
    case authorized
}

public struct PermissionState: Identifiable, Equatable, Sendable {
    public let kind: PermissionKind
    public let status: PermissionStatus
    public let title: String
    public let purpose: String
    public let guidance: String
    public let settingsURL: URL?
    public let statusDetail: String

    public var id: String { kind.rawValue }

    public init(kind: PermissionKind, status: PermissionStatus, statusDetail: String? = nil) {
        self.kind = kind
        self.status = status
        self.title = kind.title
        self.purpose = kind.purpose
        self.guidance = kind.guidance
        self.settingsURL = kind.settingsURL
        self.statusDetail = statusDetail ?? Self.defaultDetail(for: status)
    }

    private static func defaultDetail(for status: PermissionStatus) -> String {
        switch status {
        case .authorized: return L10n.permissionStatusAuthorizedDetail
        case .notDetermined: return L10n.permissionStatusNotDeterminedDetail
        case .denied: return L10n.permissionStatusDeniedDetail
        case .unknown: return L10n.permissionStatusUnknownDetail
        }
    }
}

public protocol PermissionProbing: Sendable {
    func status(for kind: PermissionKind) -> PermissionStatus
}

/// Read-only probes. `AXIsProcessTrustedWithOptions` is called with the prompt
/// option explicitly false, and `CGPreflightScreenCaptureAccess` never asks the
/// user. Request APIs are intentionally absent from this type.
public struct SystemPermissionProbe: PermissionProbing {
    public init() {}

    public func status(for kind: PermissionKind) -> PermissionStatus {
        switch kind {
        case .accessibility:
            let options = ["AXTrustedCheckOptionPrompt": false] as CFDictionary
            return AXIsProcessTrustedWithOptions(options) ? .authorized : .notDetermined
        case .screenRecording:
            return CGPreflightScreenCaptureAccess() ? .authorized : .notDetermined
        case .automation:
            return .unknown
        }
    }
}

public final class PermissionCenter: Sendable {
    private let probe: any PermissionProbing
    private let history: any PermissionHistoryStoring

    public init(
        probe: any PermissionProbing = SystemPermissionProbe(),
        history: any PermissionHistoryStoring = UserDefaultsPermissionHistory()
    ) {
        self.probe = probe
        self.history = history
    }

    public func state(for kind: PermissionKind) -> PermissionState {
        let raw = probe.status(for: kind)
        let status: PermissionStatus
        let detail: String

        switch raw {
        case .authorized:
            history.setAuthorized(kind, true)
            status = .authorized
            detail = L10n.permissionStatusAuthorizedDetail
        case .unknown:
            status = .unknown
            detail = L10n.permissionStatusUnknownDetail
        case .denied:
            status = .denied
            detail = L10n.permissionStatusDeniedDetail
        case .notDetermined:
            if history.wasAuthorized(kind) {
                status = .denied
                detail = L10n.permissionStatusRevokedDetail
            } else if history.hasAttempted(kind) {
                status = .denied
                detail = L10n.permissionStatusDeniedDetail
            } else {
                status = .notDetermined
                detail = L10n.permissionStatusNotDeterminedDetail
            }
        }

        return PermissionState(kind: kind, status: status, statusDetail: detail)
    }

    public func states() -> [PermissionState] {
        PermissionKind.allCases.map(state(for:))
    }

    /// Records that the user asked us to open System Settings for this
    /// permission. This never grants anything; it only distinguishes "not
    /// checked yet" from "checked, still not authorized".
    public func markUserOpenedSettings(for kind: PermissionKind) {
        history.markAttempted(kind)
    }
}