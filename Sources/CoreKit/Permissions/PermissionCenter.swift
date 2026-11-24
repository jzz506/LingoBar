import ApplicationServices
import CoreGraphics
import Foundation

public enum PermissionKind: String, CaseIterable, Codable, Sendable {
    case accessibility
    case screenRecording
    case automation

    public var title: String {
        switch self {
        case .accessibility: return "Accessibility"
        case .screenRecording: return "Screen Recording"
        case .automation: return "Automation"
        }
    }

    public var purpose: String {
        switch self {
        case .accessibility:
            return "Read selected text in other applications when you invoke selection translation."
        case .screenRecording:
            return "Capture the region you select for screenshot translation and OCR."
        case .automation:
            return "Reserved for external automation. Not requested in this phase."
        }
    }

    public var guidance: String {
        switch self {
        case .accessibility:
            return "Open System Settings → Privacy & Security → Accessibility and enable LingoBar. LingoBar checks status here but never prompts automatically."
        case .screenRecording:
            return "Open System Settings → Privacy & Security → Screen Recording and enable LingoBar. The capture prompt is shown only when you start a capture."
        case .automation:
            return "Automation is a P2 integration and is not requested in this build. If it is added later, macOS shows a per-app prompt and the result appears in System Settings → Privacy & Security → Automation."
        }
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

    public var id: String { kind.rawValue }

    public init(kind: PermissionKind, status: PermissionStatus) {
        self.kind = kind
        self.status = status
        self.title = kind.title
        self.purpose = kind.purpose
        self.guidance = kind.guidance
        self.settingsURL = kind.settingsURL
    }
}

public protocol PermissionProbing: Sendable {
    func status(for kind: PermissionKind) -> PermissionStatus
}

/// Read-only probes. `AXIsProcessTrusted()` and `CGPreflightScreenCaptureAccess()`
/// never prompt; request APIs are intentionally absent from this type.
public struct SystemPermissionProbe: PermissionProbing {
    public init() {}

    public func status(for kind: PermissionKind) -> PermissionStatus {
        switch kind {
        case .accessibility:
            return AXIsProcessTrusted() ? .authorized : .denied
        case .screenRecording:
            return CGPreflightScreenCaptureAccess() ? .authorized : .denied
        case .automation:
            return .unknown
        }
    }
}

public final class PermissionCenter: Sendable {
    private let probe: any PermissionProbing

    public init(probe: any PermissionProbing = SystemPermissionProbe()) {
        self.probe = probe
    }

    public func state(for kind: PermissionKind) -> PermissionState {
        PermissionState(kind: kind, status: probe.status(for: kind))
    }

    public func states() -> [PermissionState] {
        PermissionKind.allCases.map(state(for:))
    }
}
