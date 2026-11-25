import AppKit
import CoreGraphics
import CoreText
import Foundation

enum ProbeSupport {
    static func makeOCRImage() -> CGImage {
        let width = 1600
        let height = 900
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            fatalError("unable to create benchmark image context")
        }

        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.textMatrix = .identity

        draw("LingoBar OCR performance baseline", at: CGPoint(x: 80, y: 780), size: 56, in: context)
        draw("这是离线文字识别性能测试。", at: CGPoint(x: 80, y: 680), size: 44, in: context)
        draw("NiTi B2 B19' Ti89.5Cr3Sn7.5", at: CGPoint(x: 80, y: 580), size: 44, in: context)
        draw("20 K   300 °C   MPa   J·kg⁻¹·K⁻¹", at: CGPoint(x: 80, y: 480), size: 40, in: context)
        draw("Figure 1. Stress-strain response", at: CGPoint(x: 80, y: 380), size: 40, in: context)

        guard let image = context.makeImage() else {
            fatalError("unable to create benchmark image")
        }
        return image
    }

    static func draw(
        _ string: String,
        at point: CGPoint,
        size: CGFloat,
        in context: CGContext
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size),
            .foregroundColor: NSColor.black
        ]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: string, attributes: attributes)
        )
        context.textPosition = point
        CTLineDraw(line, context)
    }

    static func milliseconds(since start: ContinuousClock.Instant) -> Double {
        let duration = start.duration(to: .now)
        return Double(duration.components.seconds) * 1_000
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000
    }

    static func peakResidentBytes() -> UInt64 {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        return UInt64(max(0, usage.ru_maxrss))
    }

    static func machineArchitecture() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}