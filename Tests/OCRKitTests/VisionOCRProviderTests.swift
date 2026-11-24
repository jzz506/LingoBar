import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import OCRKit

@Suite("Vision OCR provider")
struct VisionOCRProviderTests {
    @Test("blank image returns an empty result")
    func blankImage() async throws {
        let provider = VisionOCRProvider()
        let result = try await provider.recognize(image: OCRFixtureFactory.blank())
        #expect(result.isEmpty)
        #expect(result.paragraphs.isEmpty)
        #expect(result.text.isEmpty)
    }

    @Test("mixed English and Chinese fixture preserves text and reading order")
    func mixedText() async throws {
        let provider = VisionOCRProvider()
        let result = try await provider.recognize(image: OCRFixtureFactory.mixed())

        #expect(result.text.contains("LingoBar"))
        #expect(result.text.contains("离线"))
        #expect(result.text.contains("quick"))
        #expect(result.paragraphs.count == 3)
        #expect(result.paragraphs[0].text.contains("LingoBar"))
        #expect(result.paragraphs[1].text.contains("离线"))
        #expect(result.paragraphs[2].text.contains("quick"))
        for region in result.regions {
            #expect(region.boundingBox.x >= 0)
            #expect(region.boundingBox.y >= 0)
            #expect(region.boundingBox.x + region.boundingBox.width <= 1.0001)
            #expect(region.boundingBox.y + region.boundingBox.height <= 1.0001)
        }
    }

    @Test("low-contrast text does not crash and reports whatever is found")
    func lowContrast() async throws {
        let provider = VisionOCRProvider()
        let result = try await provider.recognize(image: OCRFixtureFactory.lowContrast())
        // Recognition quality is not promised for this fixture. The contract is
        // a result (possibly empty), never a crash or a fabricated correction.
        #expect(result.regions.allSatisfy { !$0.text.isEmpty })
    }

    @Test("rotated fixture is corrected by the supplied ImageIO orientation")
    func rotatedImage() async throws {
        let upright = OCRFixtureFactory.image(
            width: 900,
            height: 300,
            lines: [("ROTATE 90 DEGREES", 50, 100, 54)]
        )
        let rotated = OCRFixtureFactory.rotated90(upright)
        let provider = VisionOCRProvider()
        let result = try await provider.recognize(image: rotated, orientation: .right)
        #expect(result.text.uppercased().contains("ROTATE"))
    }

    @Test("scientific fixture records CER, WER, tokens, order and boxes")
    func scientificFixture() async throws {
        let provider = VisionOCRProvider()
        let fixture = OCRFixtureFactory.scientificFixture()
        let result = try await provider.recognize(image: fixture.image)
        let expectedLines = fixture.groundTruth
            .components(separatedBy: "\n")
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let groundTruth = expectedLines.joined(separator: "\n")
        let tokens = ["NiTi", "B2", "B19′", "Ti89.5Cr3Sn7.5", "20 K", "300 °C", "MPa", "J·kg⁻¹·K⁻¹"]
        let actualLines = result.paragraphs.map(\.text)

        let boxOrder = result.paragraphs.map { paragraph -> String in
            let index = fixture.boxes.enumerated().max {
                OCRQualityMetrics.boundingBoxIoU(
                    predicted: paragraph.boundingBox,
                    groundTruth: $0.element
                ) < OCRQualityMetrics.boundingBoxIoU(
                    predicted: paragraph.boundingBox,
                    groundTruth: $1.element
                )
            }?.offset ?? 0
            return String(index)
        }
        let textOrder = OCRQualityMetrics.readingOrderScore(
            predicted: actualLines,
            groundTruth: expectedLines
        )
        let boxOrderScore = OCRQualityMetrics.readingOrderScore(
            predicted: boxOrder,
            groundTruth: (0..<expectedLines.count).map(String.init)
        )

        let report = OCRQualityReport(
            fixture: "synthetic-scientific",
            characterErrorRate: OCRQualityMetrics.characterErrorRate(
                predicted: result.text,
                groundTruth: groundTruth
            ),
            wordErrorRate: OCRQualityMetrics.wordErrorRate(
                predicted: result.text,
                groundTruth: groundTruth
            ),
            keyTokenAccuracy: OCRQualityMetrics.keyTokenAccuracy(
                predicted: result.text,
                tokens: tokens
            ),
            readingOrderScore: boxOrderScore,
            meanBoundingBoxIoU: zip(result.paragraphs, fixture.boxes)
                .map { OCRQualityMetrics.boundingBoxIoU(
                    predicted: $0.0.boundingBox,
                    groundTruth: $0.1
                ) }
                .reduce(0, +) / Double(max(1, min(result.paragraphs.count, fixture.boxes.count))),
            meanCenterError: zip(result.paragraphs, fixture.boxes)
                .map { OCRQualityMetrics.normalizedCenterError(
                    predicted: $0.0.boundingBox,
                    groundTruth: $0.1
                ) }
                .reduce(0, +) / Double(max(1, min(result.paragraphs.count, fixture.boxes.count))),
            lowConfidenceCount: result.lowConfidenceRegions.count,
            rawText: result.text,
            notes: [
                "Synthetic image only; not a measurement of real paper OCR.",
                "bbox ground truth is measured from synthetic CoreText drawing, not hand-labeled.",
                "readingOrderScore uses best-IoU line matching (geometry); exact-text line LCS=\(textOrder)."
            ]
        )

        print("SCIENTIFIC OCR REPORT fixture=\(report.fixture) CER=\(report.characterErrorRate) WER=\(report.wordErrorRate) tokens=\(report.keyTokenAccuracy) order=\(report.readingOrderScore) textOrder=\(textOrder) iou=\(report.meanBoundingBoxIoU) center=\(report.meanCenterError) low=\(report.lowConfidenceCount)")
        print("SCIENTIFIC OCR RAW:\n\(report.rawText)")

        #expect(!result.regions.isEmpty)
        #expect(!report.rawText.isEmpty)
    }
}
