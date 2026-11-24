import Foundation
import Testing
@testable import OCRKit

@Suite("Paragraph builder")
struct ParagraphBuilderTests {
    private func region(
        _ text: String,
        x: CGFloat,
        y: CGFloat = 0.1,
        width: CGFloat = 0.3,
        height: CGFloat = 0.1,
        confidence: Float = 0.9
    ) -> OCRRegion {
        OCRRegion(
            text: text,
            boundingBox: NormalizedRect(x: x, y: y, width: width, height: height),
            confidence: confidence
        )
    }

    @Test("regions on the same visual line are grouped left to right")
    func lineGrouping() {
        let builder = ParagraphBuilder()
        let lines = builder.lines(from: [
            region("world", x: 0.45),
            region("hello", x: 0.1),
            region("next", x: 0.1, y: 0.3)
        ])

        #expect(lines.count == 2)
        #expect(lines[0].text == "hello world")
        #expect(lines[1].text == "next")
    }

    @Test("adjacent lines in one column become a paragraph")
    func paragraphMerge() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("A sentence", x: 0.1, y: 0.10, width: 0.6),
            region("continues here", x: 0.1, y: 0.22, width: 0.6)
        ])

        #expect(paragraphs.count == 1)
        #expect(paragraphs[0].text == "A sentence continues here")
        #expect(paragraphs[0].regions.count == 2)
        #expect(paragraphs[0].boundingBox.y == 0.10)
        #expect(abs(paragraphs[0].boundingBox.height - 0.22) < 0.0001)
    }

    @Test("a large vertical gap starts a new paragraph")
    func gapBreaksParagraph() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("First", x: 0.1, y: 0.10),
            region("Second", x: 0.1, y: 0.60)
        ])

        #expect(paragraphs.count == 2)
        #expect(paragraphs.map(\.text) == ["First", "Second"])
    }

    @Test("a horizontal column shift starts a new paragraph")
    func horizontalShiftBreaksParagraph() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("Left column", x: 0.05, y: 0.10, width: 0.35),
            region("Right column", x: 0.55, y: 0.20, width: 0.35)
        ])

        #expect(paragraphs.count == 2)
    }

    @Test("CJK lines join without an inserted space")
    func cjkJoining() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("这是一个离线文字识别测试", x: 0.1, y: 0.10, width: 0.8),
            region("继续下一行", x: 0.1, y: 0.22, width: 0.8)
        ])

        #expect(paragraphs.count == 1)
        #expect(paragraphs[0].text == "这是一个离线文字识别测试继续下一行")
    }

    @Test("Latin lines receive one space and preserve original characters")
    func latinJoiningPreservesText() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("exam-", x: 0.1, y: 0.10, width: 0.3),
            region("ple", x: 0.1, y: 0.22, width: 0.3)
        ])

        #expect(paragraphs[0].text == "exam- ple")
        #expect(paragraphs[0].regions.map(\.text) == ["exam-", "ple"])
    }

    @Test("empty observations are ignored and do not create paragraphs")
    func emptyText() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("   ", x: 0.1, y: 0.1),
            region("\n", x: 0.1, y: 0.3)
        ])

        #expect(paragraphs.isEmpty)
    }

    @Test("low confidence is preserved and flagged, not dropped")
    func lowConfidence() {
        let builder = ParagraphBuilder()
        let paragraphs = builder.build(from: [
            region("uncertain", x: 0.1, y: 0.1, confidence: 0.12)
        ])

        #expect(paragraphs.count == 1)
        #expect(paragraphs[0].regions.count == 1)
        #expect(paragraphs[0].isLowConfidence)
        #expect(paragraphs[0].text == "uncertain")
    }

    @Test("lines are ordered top to bottom, then left to right")
    func readingOrder() {
        let builder = ParagraphBuilder()
        let lines = builder.lines(from: [
            region("third", x: 0.1, y: 0.5),
            region("second", x: 0.6, y: 0.3),
            region("first", x: 0.1, y: 0.1)
        ])

        #expect(lines.map(\.text) == ["first", "second", "third"])
    }

    @Test("identical boxes union to the same normalized rectangle")
    func boundingBoxUnion() {
        let builder = ParagraphBuilder()
        let box = NormalizedRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        let paragraphs = builder.build(from: [
            OCRRegion(text: "A", boundingBox: box, confidence: 1),
            OCRRegion(text: "B", boundingBox: box, confidence: 1)
        ])

        #expect(abs(paragraphs[0].boundingBox.y - box.y) < 1e-9)
        #expect(abs(paragraphs[0].boundingBox.height - box.height) < 1e-9)
    }

    @Test("CJK fragments on one line join without spaces")
    func cjkFragments() {
        let builder = ParagraphBuilder()
        let lines = builder.lines(from: [
            region("这是", x: 0.1, width: 0.1),
            region("测试", x: 0.21, width: 0.1)
        ])

        #expect(lines.count == 1)
        #expect(lines[0].text == "这是测试")
    }
}