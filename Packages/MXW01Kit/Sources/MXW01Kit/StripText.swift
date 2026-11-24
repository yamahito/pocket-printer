import CoreGraphics
import CoreText
import Foundation

/// One centred line of text, as wide as the paper.
enum StripText {
    private static let margin: CGFloat = 12

    /// Shrinks to fit, but no smaller than `minimumSize`, so it can still be read; cuts what doesn't fit then.
    static func draw(_ text: String, size: CGFloat, minimumSize: CGFloat, height: Int) -> GreyImage {
        let width = MonochromeImage.width
        var line = textLine(text, size: size)
        let available = CGFloat(width) - margin * 2
        let natural = CTLineGetTypographicBounds(line, nil, nil, nil)
        if natural > available {
            line = textLine(text, size: max(minimumSize, size * available / natural))
            if let cut = CTLineCreateTruncatedLine(line, available, .end, textLine("…", size: minimumSize)) { line = cut }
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
        return GreyImage(width: width, height: height, pixels: pixels)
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
