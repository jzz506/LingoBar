import CoreGraphics
import CoreText
import Foundation
import OCRKit

enum OCRFixtureFactory {
    static func image(
        width: Int,
        height: Int,
        lines: [(text: String, x: CGFloat, top: CGFloat, size: CGFloat)]
    ) -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        for line in lines {
            let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, line.size, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
            ]
            let attributed = NSAttributedString(string: line.text, attributes: attributes)
            let ctLine = CTLineCreateWithAttributedString(attributed)
            context.textPosition = CGPoint(x: line.x, y: CGFloat(height) - line.top - line.size)
            CTLineDraw(ctLine, context)
        }

        return context.makeImage()!
    }

    static func blank(width: Int = 400, height: Int = 200) -> CGImage {
        image(width: width, height: height, lines: [])
    }

    static func lowContrast() -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: 900,
            height: 300,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 900, height: 300))
        let font = CTFontCreateWithName("Helvetica" as CFString, 42, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.78, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: "Low contrast text", attributes: attributes)
        )
        context.textPosition = CGPoint(x: 40, y: 130)
        CTLineDraw(line, context)
        return context.makeImage()!
    }

    static func rotated90(_ source: CGImage) -> CGImage {
        let width = source.width
        let height = source.height
        let context = CGContext(
            data: nil,
            width: height,
            height: width,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.translateBy(x: CGFloat(height) / 2, y: CGFloat(width) / 2)
        context.rotate(by: .pi / 2)
        context.draw(source, in: CGRect(
            x: -CGFloat(width) / 2,
            y: -CGFloat(height) / 2,
            width: CGFloat(width),
            height: CGFloat(height)
        ))
        return context.makeImage()!
    }

    struct ScientificFixture {
        let image: CGImage
        let boxes: [NormalizedRect]
        let groundTruth: String
    }

    static func scientificFixture() -> ScientificFixture {
        let width = 1400
        let height = 700
        let specs: [(String, CGFloat, CGFloat, CGFloat)] = [
            ("NiTi B2 B19′ Ti89.5Cr3Sn7.5", 50, 40, 46),
            ("20 K   300 °C   MPa   J·kg⁻¹·K⁻¹", 50, 150, 40),
            ("Figure 1. Stress-strain response", 50, 280, 38)
        ]
        var boxes: [NormalizedRect] = []
        for spec in specs {
            let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, spec.3, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font
            ]
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(string: spec.0, attributes: attributes)
            )
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let textWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            boxes.append(NormalizedRect(
                x: spec.1 / CGFloat(width),
                y: spec.2 / CGFloat(height),
                width: textWidth / CGFloat(width),
                height: (ascent + descent) / CGFloat(height)
            ))
        }
        let lines = specs.map { (text: $0.0, x: $0.1, top: $0.2, size: $0.3) }
        return ScientificFixture(
            image: image(width: width, height: height, lines: lines),
            boxes: boxes,
            groundTruth: specs.map(\.0).joined(separator: "\n")
        )
    }

    static func mixed() -> CGImage {
        image(
            width: 1200,
            height: 520,
            lines: [
                ("LingoBar OCR Test", 60, 60, 56),
                ("这是一个离线文字识别测试。", 60, 180, 44),
                ("The quick brown fox jumps over the lazy dog.", 60, 320, 34)
            ]
        )
    }
}
