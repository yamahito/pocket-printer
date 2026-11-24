import CoreGraphics
import CoreText
import Foundation

/// A short strip with a printer's name, to see which printer is which.
public enum IdentifyStrip {
    private static let height = 112
    private static let margin: CGFloat = 12

    public static func make(_ name: String) -> MonochromeImage {
        let width = MonochromeImage.width
        var line = textLine(name, size: 56)
        let available = CGFloat(width) - margin * 2
        let natural = CTLineGetTypographicBounds(line, nil, nil, nil)
        if natural > available {
            // Shrink to fit, but not so far that it can't be read; cut what still doesn't fit.
            line = textLine(name, size: max(22, 56 * available / natural))
            if let cut = CTLineCreateTruncatedLine(line, available, .end, textLine("…", size: 22)) { line = cut }
        }

        var pixels = [UInt8](repeating: 255, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let used = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            context.textPosition = CGPoint(
                x: max(margin, (CGFloat(width) - used) / 2),
                y: (CGFloat(height) - ascent - descent) / 2 + descent)
            CTLineDraw(line, context)
        }
        return MonochromeImage(height: height, pixels: pixels.map { $0 < 128 })
    }

    private static func textLine(_ text: String, size: CGFloat) -> CTLine {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ]))
    }
}
