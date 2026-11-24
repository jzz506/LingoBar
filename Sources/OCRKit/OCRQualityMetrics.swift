import Foundation

/// Deterministic quality measurements for OCR fixtures.
///
/// These are reporting helpers, not automatic correction. Callers must publish
/// the raw OCR output alongside any score, and must not present a corrected
/// string as the recognizer's output.
public enum OCRQualityMetrics {
    public static func characterErrorRate(
        predicted: String,
        groundTruth: String
    ) -> Double {
        let expected = Array(groundTruth)
        guard !expected.isEmpty else { return predicted.isEmpty ? 0 : 1 }
        return Double(editDistance(Array(predicted), expected)) / Double(expected.count)
    }

    public static func wordErrorRate(
        predicted: String,
        groundTruth: String
    ) -> Double {
        let expected = groundTruth.split(whereSeparator: \.isWhitespace).map(String.init)
        let actual = predicted.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !expected.isEmpty else { return actual.isEmpty ? 0 : 1 }
        return Double(editDistance(actual, expected)) / Double(expected.count)
    }

    public static func keyTokenAccuracy(
        predicted: String,
        tokens: [String]
    ) -> Double {
        guard !tokens.isEmpty else { return 1 }
        let matched = tokens.filter { predicted.contains($0) }.count
        return Double(matched) / Double(tokens.count)
    }

    /// Longest-common-subsequence coverage of ground-truth reading order.
    public static func readingOrderScore(
        predicted: [String],
        groundTruth: [String]
    ) -> Double {
        guard !groundTruth.isEmpty else { return predicted.isEmpty ? 1 : 0 }
        return Double(longestCommonSubsequence(predicted, groundTruth)) / Double(groundTruth.count)
    }

    public static func boundingBoxIoU(
        predicted: NormalizedRect,
        groundTruth: NormalizedRect
    ) -> Double {
        Double(predicted.intersectionOverUnion(groundTruth))
    }

    /// Center offset normalized by the image width/height. Returns the
    /// Euclidean distance in normalized image units.
    public static func normalizedCenterError(
        predicted: NormalizedRect,
        groundTruth: NormalizedRect
    ) -> Double {
        let dx = Double(predicted.center.x - groundTruth.center.x)
        let dy = Double(predicted.center.y - groundTruth.center.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    private static func editDistance<T: Equatable>(_ lhs: [T], _ rhs: [T]) -> Int {
        if lhs.isEmpty { return rhs.count }
        if rhs.isEmpty { return lhs.count }
        var previous = Array(0...rhs.count)
        var current = Array(repeating: 0, count: rhs.count + 1)
        for i in 1...lhs.count {
            current[0] = i
            for j in 1...rhs.count {
                let cost = lhs[i - 1] == rhs[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + cost
                )
            }
            swap(&previous, &current)
        }
        return previous[rhs.count]
    }

    private static func longestCommonSubsequence<T: Equatable>(
        _ lhs: [T],
        _ rhs: [T]
    ) -> Int {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        var previous = Array(repeating: 0, count: rhs.count + 1)
        var current = previous
        for i in 1...lhs.count {
            for j in 1...rhs.count {
                if lhs[i - 1] == rhs[j - 1] {
                    current[j] = previous[j - 1] + 1
                } else {
                    current[j] = max(previous[j], current[j - 1])
                }
            }
            swap(&previous, &current)
            current = Array(repeating: 0, count: rhs.count + 1)
        }
        return previous[rhs.count]
    }
}

public struct OCRQualityReport: Codable, Sendable, Equatable {
    public let fixture: String
    public let characterErrorRate: Double
    public let wordErrorRate: Double
    public let keyTokenAccuracy: Double
    public let readingOrderScore: Double
    public let meanBoundingBoxIoU: Double
    public let meanCenterError: Double
    public let lowConfidenceCount: Int
    public let rawText: String
    public let notes: [String]

    public init(
        fixture: String,
        characterErrorRate: Double,
        wordErrorRate: Double,
        keyTokenAccuracy: Double,
        readingOrderScore: Double,
        meanBoundingBoxIoU: Double,
        meanCenterError: Double,
        lowConfidenceCount: Int,
        rawText: String,
        notes: [String] = []
    ) {
        self.fixture = fixture
        self.characterErrorRate = characterErrorRate
        self.wordErrorRate = wordErrorRate
        self.keyTokenAccuracy = keyTokenAccuracy
        self.readingOrderScore = readingOrderScore
        self.meanBoundingBoxIoU = meanBoundingBoxIoU
        self.meanCenterError = meanCenterError
        self.lowConfidenceCount = lowConfidenceCount
        self.rawText = rawText
        self.notes = notes
    }
}