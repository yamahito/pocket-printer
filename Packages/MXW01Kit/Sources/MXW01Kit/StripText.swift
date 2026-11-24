import CoreGraphics
import CoreText

/// Text for the test strips.
enum StripText {
    /// Anti-aliased black text on white, each piece centred on its `x`.
    static func draw(_ pieces: [(text: String, size: CGFloat, x: Int)], height: Int) -> GreyImage {
        let width = ShadeImage.width
        var pixels = [UInt8](repeating: 255, count: width * height)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            for piece in pieces {
                let line = IdentifyStrip.textLine(piece.text, size: piece.size)
                var ascent: CGFloat = 0, descent: CGFloat = 0
                let used = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
                context.textPosition = CGPoint(
                    x: CGFloat(piece.x) - used / 2, y: (CGFloat(height) - ascent - descent) / 2 + descent)
                CTLineDraw(line, context)
            }
        }
        return GreyImage(width: width, height: height, pixels: pixels)
    }
}
