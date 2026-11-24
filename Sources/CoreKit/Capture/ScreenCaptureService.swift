import CoreGraphics
import Foundation
#if canImport(ScreenCaptureKit)
import ScreenCaptureKit
#endif

/// An immutable captured bitmap plus its pixel dimensions.
public struct CapturedImage: @unchecked Sendable {
    public let image: CGImage
    public let pixelSize: CGSize

    public init(image: CGImage, pixelSize: CGSize) {
        self.image = image
        self.pixelSize = pixelSize
    }
}

public enum ScreenCaptureError: Error, Sendable, Equatable {
    case permissionDenied
    case noDisplay(UInt32)
    case invalidSelection
    case captureFailed(String)
}

extension ScreenCaptureError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen recording permission is required."
        case let .noDisplay(id):
            return "Display \(id) is no longer available."
        case .invalidSelection:
            return "The selected region is empty."
        case let .captureFailed(reason):
            return "Screen capture failed: \(reason)"
        }
    }
}

public protocol ScreenCapturing: Sendable {
    func capture(screen: ScreenDescriptor, pixelRect: CGRect) async throws -> CapturedImage
}

#if canImport(ScreenCaptureKit)
/// Real ScreenCaptureKit implementation. Construction is side-effect free;
/// `capture` is the only operation that needs screen-recording permission.
@available(macOS 14.0, *)
public struct SystemScreenCaptureService: ScreenCapturing {
    public init() {}

    public func capture(
        screen: ScreenDescriptor,
        pixelRect: CGRect
    ) async throws -> CapturedImage {
        guard CGPreflightScreenCaptureAccess() else {
            throw ScreenCaptureError.permissionDenied
        }

        let bounds = CGRect(
            x: 0,
            y: 0,
            width: screen.pixelWidth,
            height: screen.pixelHeight
        )
        let rect = pixelRect.standardized.intersection(bounds)
        guard !rect.isNull, !rect.isEmpty, rect.width >= 1, rect.height >= 1 else {
            throw ScreenCaptureError.invalidSelection
        }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: true
            )
        } catch {
            throw ScreenCaptureError.captureFailed("unable to enumerate displays")
        }

        guard let display = content.displays.first(where: { $0.displayID == screen.id }) else {
            throw ScreenCaptureError.noDisplay(screen.id)
        }

        let configuration = SCStreamConfiguration()
        configuration.width = screen.pixelWidth
        configuration.height = screen.pixelHeight
        configuration.showsCursor = false
        configuration.capturesAudio = false

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let image: CGImage
        do {
            image = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: configuration
            )
        } catch {
            throw ScreenCaptureError.captureFailed("display capture failed")
        }

        guard let cropped = image.cropping(to: rect) else {
            throw ScreenCaptureError.invalidSelection
        }
        return CapturedImage(
            image: cropped,
            pixelSize: CGSize(width: rect.width, height: rect.height)
        )
    }
}
#endif
