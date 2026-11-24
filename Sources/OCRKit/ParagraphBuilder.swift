import Foundation

/// One visual line produced by grouping raw observations.
public struct OCRLine: Sendable, Equatable {
    public let regions: [OCRRegion]
    public let boundingBox: NormalizedRect

    public init(regions: [OCRRegion], boundingBox: NormalizedRect) {
        self.regions = regions
        self.boundingBox = boundingBox
    }

    public var text: String {
        regions.map(\.text).joined(separator: " ")
    }

    public var isLowConfidence: Bool {
        regions.contains(where: \.isLowConfidence)
    }
}

/// Basic P0 paragraph builder: top-to-bottom lines, then conservative
/// paragraph merging. It does not attempt multi-column reconstruction,
/// table cells or vertical writing; those are P2 work.
public struct ParagraphBuilder: Sendable {
    public struct Configuration: Sendable, Equatable {
        /// Two boxes belong to the same line when their vertical overlap is
        /// greater than this fraction of the shorter box.
        public var lineVerticalOverlap: CGFloat
        /// Two lines merge when their horizontal overlap is greater than this
        /// fraction of the narrower line.
        public var paragraphHorizontalOverlap: CGFloat
        /// Maximum vertical gap, as a multiple of the median line height.
        public var paragraphLineGapMultiplier: CGFloat
        /// Maximum relative height difference between merged lines.
        public var paragraphHeightDifference: CGFloat
        /// P0 deliberately preserves a line-final hyphen. Removing it would
        /// rewrite the recognizer's text rather than merely joining lines.
        public var joinHyphenatedLines: Bool

        public init(
            lineVerticalOverlap: CGFloat = 0.5,
            paragraphHorizontalOverlap: CGFloat = 0.3,
            paragraphLineGapMultiplier: CGFloat = 1.8,
            paragraphHeightDifference: CGFloat = 0.4,
            joinHyphenatedLines: Bool = false
        ) {
            self.lineVerticalOverlap = lineVerticalOverlap
            self.paragraphHorizontalOverlap = paragraphHorizontalOverlap
            self.paragraphLineGapMultiplier = paragraphLineGapMultiplier
            self.paragraphHeightDifference = paragraphHeightDifference
            self.joinHyphenatedLines = joinHyphenatedLines
        }
    }

    public var configuration: Configuration

    public init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
    }

    public func lines(from regions: [OCRRegion]) -> [OCRLine] {
        let candidates = regions
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted(by: readingOrder)

        var mutableLines: [(regions: [OCRRegion], bounds: NormalizedRect)] = []

        for region in candidates {
            if let index = mutableLines.firstIndex(where: {
                verticalOverlapRatio(region.boundingBox, $0.bounds)
                    > configuration.lineVerticalOverlap
            }) {
                mutableLines[index].regions.append(region)
                mutableLines[index].bounds = mutableLines[index].bounds.union(region.boundingBox)
            } else {
                mutableLines.append(([region], region.boundingBox))
            }
        }

        return mutableLines
            .map { entry in
                OCRLine(
                    regions: entry.regions.sorted { $0.boundingBox.x < $1.boundingBox.x },
                    boundingBox: entry.bounds
                )
            }
            .sorted { lhs, rhs in
                if abs(lhs.boundingBox.y - rhs.boundingBox.y) > 0.001 {
                    return lhs.boundingBox.y < rhs.boundingBox.y
                }
                return lhs.boundingBox.x < rhs.boundingBox.x
            }
    }

    public func build(from regions: [OCRRegion]) -> [OCRParagraph] {
        let orderedLines = lines(from: regions)
        guard !orderedLines.isEmpty else { return [] }

        let medianHeight = median(orderedLines.map(\.boundingBox.height))
        var groups: [[OCRLine]] = []

        for line in orderedLines {
            if var lastGroup = groups.last, let previous = lastGroup.last,
               shouldMerge(line, after: previous, medianHeight: medianHeight) {
                lastGroup.append(line)
                groups[groups.count - 1] = lastGroup
            } else {
                groups.append([line])
            }
        }

        return groups.map { group in
            let allRegions = group.flatMap(\.regions)
            let text = join(group.map(\.text))
            let bounds = group.dropFirst().reduce(group[0].boundingBox) {
                $0.union($1.boundingBox)
            }
            return OCRParagraph(text: text, regions: allRegions, boundingBox: bounds)
        }
    }

    private func shouldMerge(
        _ line: OCRLine,
        after previous: OCRLine,
        medianHeight: CGFloat
    ) -> Bool {
        let horizontalOverlap = horizontalOverlapRatio(
            line.boundingBox,
            previous.boundingBox
        )
        guard horizontalOverlap > configuration.paragraphHorizontalOverlap else {
            return false
        }

        // "Line spacing" is measured top-to-top (baseline-like), not as the
        // whitespace gap. The latter is too sensitive to font ascender/descender
        // differences and would merge headings into the following body line.
        let lineSpacing = abs(line.boundingBox.y - previous.boundingBox.y)
        let maximumSpacing = medianHeight * configuration.paragraphLineGapMultiplier
        guard lineSpacing <= maximumSpacing else { return false }

        let heights = [line.boundingBox.height, previous.boundingBox.height]
        guard let tallest = heights.max(), tallest > 0 else { return false }
        let difference = abs(heights[0] - heights[1]) / tallest
        return difference < configuration.paragraphHeightDifference
    }

    private func join(_ lines: [String]) -> String {
        guard var result = lines.first else { return "" }
        for next in lines.dropFirst() {
            if result.hasSuffix(" ") || next.hasPrefix(" ") {
                result += next
            } else if configuration.joinHyphenatedLines,
                      result.hasSuffix("-"),
                      !result.hasSuffix(" -") {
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

    private func readingOrder(_ lhs: OCRRegion, _ rhs: OCRRegion) -> Bool {
        if abs(lhs.boundingBox.y - rhs.boundingBox.y) > 0.001 {
            return lhs.boundingBox.y < rhs.boundingBox.y
        }
        return lhs.boundingBox.x < rhs.boundingBox.x
    }

    private func verticalOverlapRatio(
        _ lhs: NormalizedRect,
        _ rhs: NormalizedRect
    ) -> CGFloat {
        let overlap = max(
            0,
            min(lhs.y + lhs.height, rhs.y + rhs.height) - max(lhs.y, rhs.y)
        )
        let shorter = min(lhs.height, rhs.height)
        guard shorter > 0 else { return 0 }
        return overlap / shorter
    }

    private func horizontalOverlapRatio(
        _ lhs: NormalizedRect,
        _ rhs: NormalizedRect
    ) -> CGFloat {
        let overlap = max(
            0,
            min(lhs.x + lhs.width, rhs.x + rhs.width) - max(lhs.x, rhs.x)
        )
        let narrower = min(lhs.width, rhs.width)
        guard narrower > 0 else { return 0 }
        return overlap / narrower
    }

    private func median(_ values: [CGFloat]) -> CGFloat {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    private func lastCharacterIsCJK(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.last else { return false }
        return isCJK(scalar)
    }

    private func firstCharacterIsCJK(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.first else { return false }
        return isCJK(scalar)
    }

    private func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF,   // Hiragana + Katakana
             0x3400...0x4DBF,   // CJK Extension A
             0x4E00...0x9FFF,   // CJK Unified Ideographs
             0xAC00...0xD7AF,   // Hangul syllables
             0xF900...0xFAFF:   // CJK compatibility ideographs
            return true
        default:
            return false
        }
    }
}