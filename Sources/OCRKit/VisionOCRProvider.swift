import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Offline Vision text recognizer.
///
/// Vision is invoked only when `recognize` is called. Construction performs no
/// permission request, downloads no language data and touches no network.
public struct VisionOCRProvider: OCRRecognizing, Sendable {
    public var configuration: OCRConfiguration
    public var paragraphBuilder: ParagraphBuilder

    public init(
        configuration: OCRConfiguration = OCRConfiguration(),
        paragraphBuilder: ParagraphBuilder = ParagraphBuilder()
    ) {
        self.configuration = configuration
        self.paragraphBuilder = paragraphBuilder
    }

    public func recognize(
        image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> OCRResult {
        guard image.width > 0, image.height > 0 else {
            throw OCRError.invalidImage
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = configuration.recognitionLevel == .accurate ? .accurate : .fast
        request.usesLanguageCorrection = configuration.usesLanguageCorrection
        request.automaticallyDetectsLanguage = configuration.automaticallyDetectsLanguage
        if !configuration.recognitionLanguages.isEmpty {
            request.recognitionLanguages = configuration.recognitionLanguages
        }

        let handler = VNImageRequestHandler(
            cgImage: image,
            orientation: orientation,
            options: [:]
        )

        do {
            try handler.perform([request])
        } catch {
            throw OCRError.recognitionFailed("Vision text recognition did not complete")
        }

        guard let observations = request.results else {
            return OCRResult(regions: [], paragraphs: [])
        }

        let regions = observations.compactMap { observation -> OCRRegion? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }

            return VisionOCRMapping.region(
                text: text,
                visionBoundingBox: observation.boundingBox,
                confidence: candidate.confidence
            )
        }

        let paragraphs = paragraphBuilder.build(from: regions)
        return OCRResult(regions: regions, paragraphs: paragraphs)
    }
}
/// Pure conversion from Vision's bottom-left normalized boxes to OCRKit's
/// top-left normalized model. Kept separate so the coordinate convention can
/// be tested without invoking Vision.
public enum VisionOCRMapping {
    public static func region(
        text: String,
        visionBoundingBox box: CGRect,
        confidence: Float
    ) -> OCRRegion {
        let topLeft = CGRect(
            x: box.minX,
            y: 1 - box.maxY,
            width: box.width,
            height: box.height
        )
        return OCRRegion(
            text: text,
            boundingBox: NormalizedRect(clamping: topLeft),
            confidence: confidence
        )
    }
}
