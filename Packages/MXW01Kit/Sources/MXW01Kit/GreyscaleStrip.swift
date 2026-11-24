import CoreGraphics
import CoreText

/// A strip for checking greyscale printing on paper: which shades can be told apart, whether
/// pixel pairs are the right way round, and whether anti-aliased text looks better.
public enum GreyscaleStrip {
    static let title = 0..<40
    static let bars = 40..<120
    static let labels = 120..<148
    static let gradient = 156..<220
    static let lines = 232..<272
    static let diagonals = 280..<320
    static let greyText = 332..<392
    static let plainText = 396..<456
    private static let height = 470
    private static let sample = "Handgloves 0123 & \u{00A3}45"

    public static func make() -> ShadeImage {
        let width = ShadeImage.width
        var image = ShadeImage(height: height)
        func draw(_ rows: Range<Int>, _ shade: (_ x: Int, _ y: Int) -> UInt8) {
            for y in rows { for x in 0..<width { image[x, y] = shade(x, y - rows.lowerBound) } }
        }
        /// Text in plain black and white.
        func plain(_ grey: GreyImage) -> (Int, Int) -> UInt8 { { grey[$0, $1] < 128 ? 15 : 0 } }

        draw(title, plain(text([("Greyscale test", 26, width / 2)], height: title.count)))

        let barWidth = width / 16
        draw(bars) { x, _ in UInt8(x / barWidth) }
        draw(labels, plain(text((0..<16).map { ("\($0)", 16, $0 * barWidth + barWidth / 2) }, height: labels.count)))

        let ramp = dithered(GreyImage(
            width: width, height: gradient.count,
            pixels: (0..<width * gradient.count).map { UInt8(255 - ($0 % width) * 255 / (width - 1)) }))
        draw(gradient) { x, y in ramp[y * width + x] }

        // One-pixel lines, then two-pixel lines that fill a pair, then two-pixel lines that cross
        // two pairs. If pairs were swapped, the last group would come out as split lines.
        draw(lines) { x, _ in
            switch x {
            case 0..<128: x % 4 == 0 ? 15 : 0
            case 128..<256: x % 8 < 2 ? 15 : 0
            default: (1...2).contains(x % 8) ? 15 : 0
            }
        }
        // Thin diagonals would come out jagged.
        draw(diagonals) { x, y in (x + y) % 16 == 0 ? 15 : 0 }

        let samples = text([(sample, 30, width / 2)], height: greyText.count)
        draw(greyText) { ShadeImage.nearestShade(to: samples[$0, $1]) }
        draw(plainText, plain(samples))
        return image
    }

    /// Shades with each pixel's rounding error spread to its neighbours (Floyd–Steinberg).
    private static func dithered(_ grey: GreyImage) -> [UInt8] {
        let width = grey.width
        var levels = grey.pixels.map(Float.init)
        var shades = [UInt8](repeating: 0, count: levels.count)
        for y in 0..<grey.height {
            for x in 0..<width {
                let index = y * width + x
                let shade = ShadeImage.nearestShade(to: UInt8(min(255, max(0, levels[index]))))
                shades[index] = shade
                let error = levels[index] - Float(255 - Int(shade) * 17)
                if x + 1 < width { levels[index + 1] += error * 7 / 16 }
                if y + 1 < grey.height {
                    let below = index + width
                    if x > 0 { levels[below - 1] += error * 3 / 16 }
                    levels[below] += error * 5 / 16
                    if x + 1 < width { levels[below + 1] += error * 1 / 16 }
                }
            }
        }
        return shades
    }

    /// Anti-aliased black text on white, each piece centred on its `x`.
    private static func text(_ pieces: [(text: String, size: CGFloat, x: Int)], height: Int) -> GreyImage {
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
