import CoreGraphics
import Foundation
import ImageIO

/// A rectangle normalized to the image, with a top-left origin.
///
/// Vision returns bottom-left normalized rectangles. `VisionOCRProvider`
/// converts them before constructing an `OCRRegion`; downstream layout code
/// therefore never has to guess the origin convention.
public struct NormalizedRect: Codable, Sendable, Equatable {
    public let x: CGFloat
    public let y: CGFloat
    public let width: CGFloat
    public let height: CGFloat

    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(clamping rect: CGRect) {
        let standardized = rect.standardized
        let minX = max(0, min(1, standardized.minX))
        let minY = max(0, min(1, standardized.minY))
        let maxX = max(minX, min(1, standardized.maxX))
        let maxY = max(minY, min(1, standardized.maxY))
        self.init(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    public var center: CGPoint {
        CGPoint(x: x + width / 2, y: y + height / 2)
    }

    public var isEmpty: Bool {
        width <= 0 || height <= 0
    }

    public func union(_ other: NormalizedRect) -> NormalizedRect {
        let minX = min(x, other.x)
        let minY = min(y, other.y)
        let maxX = max(x + width, other.x + other.width)
        let maxY = max(y + height, other.y + other.height)
        return NormalizedRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    public func intersection(_ other: NormalizedRect) -> NormalizedRect? {
        let minX = max(x, other.x)
        let minY = max(y, other.y)
        let maxX = min(x + width, other.x + other.width)
        let maxY = min(y + height, other.y + other.height)
        guard maxX > minX, maxY > minY else { return nil }
        return NormalizedRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Intersection-over-union in normalized image coordinates.
    public func intersectionOverUnion(_ other: NormalizedRect) -> CGFloat {
        guard let intersection = intersection(other) else { return 0 }
        let intersectionArea = intersection.width * intersection.height
        let unionArea = width * height + other.width * other.height - intersectionArea
        guard unionArea > 0 else { return 0 }
        return intersectionArea / unionArea
    }
}

/// One raw text observation. `text` is exactly what the recognizer returned;
/// paragraph building never rewrites characters inside it.
public struct OCRRegion: Codable, Sendable, Equatable {
    public let text: String
    public let boundingBox: NormalizedRect
    public let confidence: Float

    public init(text: String, boundingBox: NormalizedRect, confidence: Float) {
        self.text = text
        self.boundingBox = boundingBox
        self.confidence = confidence
    }

    public var isLowConfidence: Bool {
        confidence < 0.3
    }
}

/// A post-processed paragraph. `regions` preserves the raw observations and
/// their boxes; `text` is only the line-joining result described by
/// `ParagraphBuilder`, not a correction of OCR characters.
public struct OCRParagraph: Codable, Sendable, Equatable {
    public let text: String
    public let regions: [OCRRegion]
    public let boundingBox: NormalizedRect

    public init(text: String, regions: [OCRRegion], boundingBox: NormalizedRect) {
        self.text = text
        self.regions = regions
        self.boundingBox = boundingBox
    }

    public var isLowConfidence: Bool {
        regions.contains(where: \.isLowConfidence)
    }
}

public struct OCRResult: Codable, Sendable, Equatable {
    public let regions: [OCRRegion]
    public let paragraphs: [OCRParagraph]

    public init(regions: [OCRRegion], paragraphs: [OCRParagraph]) {
        self.regions = regions
        self.paragraphs = paragraphs
    }

    public var text: String {
        paragraphs.map(\.text).joined(separator: "\n")
    }

    public var isEmpty: Bool {
        regions.isEmpty
    }

    public var lowConfidenceRegions: [OCRRegion] {
        regions.filter(\.isLowConfidence)
    }
}

public enum OCRRecognitionLevel: String, Codable, Sendable {
    case accurate
    case fast
}

public struct OCRConfiguration: Codable, Sendable, Equatable {
    public var recognitionLanguages: [String]
    public var recognitionLevel: OCRRecognitionLevel
    public var usesLanguageCorrection: Bool
    public var automaticallyDetectsLanguage: Bool

    public init(
        recognitionLanguages: [String] = ["zh-Hans", "en-US"],
        recognitionLevel: OCRRecognitionLevel = .accurate,
        usesLanguageCorrection: Bool = true,
        automaticallyDetectsLanguage: Bool = true
    ) {
        self.recognitionLanguages = recognitionLanguages
        self.recognitionLevel = recognitionLevel
        self.usesLanguageCorrection = usesLanguageCorrection
        self.automaticallyDetectsLanguage = automaticallyDetectsLanguage
    }
}

public enum OCRError: Error, Sendable, Equatable {
    case invalidImage
    case recognitionFailed(String)
    case unsupportedLanguage(String)
}

extension OCRError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "The image is empty or invalid."
        case let .recognitionFailed(reason):
            return "OCR failed: \(reason)"
        case let .unsupportedLanguage(language):
            return "OCR language is not supported: \(language)"
        }
    }
}

public protocol OCRRecognizing: Sendable {
    func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult
}

public extension OCRRecognizing {
    func recognize(image: CGImage) async throws -> OCRResult {
        try await recognize(image: image, orientation: .up)
    }
}

/// Shared, explicit text joining used for visual lines and paragraphs.
/// It only decides whether a space is needed; it never edits characters.
enum OCRTextJoiner {
    static func join(_ fragments: [String], joinHyphenatedLines: Bool = false) -> String {
        guard var result = fragments.first else { return "" }
        for next in fragments.dropFirst() {
            if result.hasSuffix(" ") || next.hasPrefix(" ") {
                result += next
            } else if joinHyphenatedLines, result.hasSuffix("-"), !result.hasSuffix(" -") {
                result.removeLast()
                result += next
            } else if lastCharacterIsCJK(result) || firstCharacterIsCJK(next) {
                result += next
            } else {
                result += " " + next
            }
        }
        return result
    }

    private static func lastCharacterIsCJK(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.last else { return false }
        return isCJK(scalar)
    }

    private static func firstCharacterIsCJK(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.first else { return false }
        return isCJK(scalar)
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
             0xAC00...0xD7AF, 0xF900...0xFAFF:
            return true
        default:
            return false
        }
    }
}
