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

        draw(title, plain(StripText.draw([("Greyscale test", 26, width / 2)], height: title.count)))

        let barWidth = width / 16
        draw(bars) { x, _ in UInt8(x / barWidth) }
        draw(labels, plain(StripText.draw((0..<16).map { ("\($0)", 16, $0 * barWidth + barWidth / 2) }, height: labels.count)))

        let ramp = Dither.apply(ShadePalette.even, to: GreyImage(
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

        let samples = StripText.draw([(sample, 30, width / 2)], height: greyText.count)
        draw(greyText) { ShadeImage.nearestShade(to: samples[$0, $1]) }
        draw(plainText, plain(samples))
        return image
    }
}
