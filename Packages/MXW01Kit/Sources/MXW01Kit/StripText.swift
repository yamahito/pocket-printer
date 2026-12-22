import CoreGraphics
import CoreText
import Foundation

/// One centred line of text, as wide as the paper.
enum StripText {
    private static let margin: CGFloat = 12

    /// Shrinks to fit, but no smaller than `minimumSize`, so it can still be read; cuts what doesn't fit then.
    static func draw(_ text: String, size: CGFloat, minimumSize: CGFloat, height: Int) -> GreyImage {
        let width = MonochromeImage.width
        var line = fitted(text, size: size, minimumSize: minimumSize)
        if !isWithin(line), let cut = CTLineCreateTruncatedLine(line, available, .end, textLine("…", size: minimumSize)) {
            line = cut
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

    private static let available = CGFloat(MonochromeImage.width) - margin * 2

    /// Whether the text fits whole, without being cut.
    static func fits(_ text: String, size: CGFloat, minimumSize: CGFloat) -> Bool {
        isWithin(fitted(text, size: size, minimumSize: minimumSize))
    }

    private static func isWithin(_ line: CTLine) -> Bool {
        CTLineGetTypographicBounds(line, nil, nil, nil) <= available
    }

    /// The largest size that fits, in half-point steps, but no smaller than `minimumSize`.
    /// Text doesn't narrow exactly in proportion to its size, so each size is measured.
    private static func fitted(_ text: String, size: CGFloat, minimumSize: CGFloat) -> CTLine {
        var size = size
        var line = textLine(text, size: size)
        while !isWithin(line), size > minimumSize {
            size = max(minimumSize, size - 0.5)
            line = textLine(text, size: size)
        }
        return line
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
