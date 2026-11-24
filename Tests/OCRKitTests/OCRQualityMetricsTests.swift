import Foundation
import Testing
@testable import OCRKit

@Suite("OCR quality metrics")
struct OCRQualityMetricsTests {
    @Test("character error rate uses edit distance over ground-truth length")
    func characterErrorRate() {
        #expect(OCRQualityMetrics.characterErrorRate(
            predicted: "abcd",
            groundTruth: "abxd"
        ) == 0.25)
        #expect(OCRQualityMetrics.characterErrorRate(
            predicted: "same",
            groundTruth: "same"
        ) == 0)
        #expect(OCRQualityMetrics.characterErrorRate(
            predicted: "",
            groundTruth: ""
        ) == 0)
    }

    @Test("word error rate counts whitespace-separated tokens")
    func wordErrorRate() {
        #expect(abs(OCRQualityMetrics.wordErrorRate(
            predicted: "a b c",
            groundTruth: "a x c"
        ) - 1.0 / 3.0) < 0.0001)
    }

    @Test("key token accuracy requires exact substring matches")
    func keyTokens() {
        let text = "NiTi B2 Ti89.5Cr3Sn7.5 at 20 K"
        #expect(OCRQualityMetrics.keyTokenAccuracy(
            predicted: text,
            tokens: ["NiTi", "B2", "Ti89.5Cr3Sn7.5", "20 K"]
        ) == 1)
        #expect(OCRQualityMetrics.keyTokenAccuracy(
            predicted: text,
            tokens: ["NiTi", "B19′"]
        ) == 0.5)
    }

    @Test("reading order score is LCS coverage")
    func readingOrder() {
        #expect(OCRQualityMetrics.readingOrderScore(
            predicted: ["a", "b", "c"],
            groundTruth: ["a", "b", "c"]
        ) == 1)
        #expect(OCRQualityMetrics.readingOrderScore(
            predicted: ["a", "c", "b"],
            groundTruth: ["a", "b", "c"]
        ) == 2.0 / 3.0)
    }

    @Test("bounding box IoU and center error use normalized coordinates")
    func boxes() {
        let box = NormalizedRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        #expect(abs(OCRQualityMetrics.boundingBoxIoU(
            predicted: box,
            groundTruth: box
        ) - 1) < 1e-9)
        #expect(OCRQualityMetrics.normalizedCenterError(
            predicted: box,
            groundTruth: box
        ) == 0)

        let shifted = NormalizedRect(x: 0.2, y: 0.2, width: 0.3, height: 0.1)
        #expect(OCRQualityMetrics.boundingBoxIoU(
            predicted: shifted,
            groundTruth: box
        ) > 0)
        #expect(abs(OCRQualityMetrics.normalizedCenterError(
            predicted: shifted,
            groundTruth: box
        ) - 0.1) < 1e-9)
    }

    @Test("Vision bottom-left boxes convert to top-left normalized boxes")
    func visionMapping() {
        let region = VisionOCRMapping.region(
            text: "hello",
            visionBoundingBox: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1),
            confidence: 0.8
        )

        #expect(abs(region.boundingBox.x - 0.1) < 1e-9)
        #expect(abs(region.boundingBox.y - 0.7) < 1e-9)
        #expect(abs(region.boundingBox.width - 0.3) < 1e-9)
        #expect(abs(region.boundingBox.height - 0.1) < 1e-9)
        #expect(region.text == "hello")
    }

    @Test("out-of-range Vision boxes are clamped")
    func clampedBox() {
        let region = VisionOCRMapping.region(
            text: "edge",
            visionBoundingBox: CGRect(x: -0.1, y: -0.2, width: 1.3, height: 1.4),
            confidence: 0.5
        )

        #expect(region.boundingBox.x == 0)
        #expect(region.boundingBox.y == 0)
        #expect(region.boundingBox.width == 1)
        #expect(region.boundingBox.height == 1)
    }
}