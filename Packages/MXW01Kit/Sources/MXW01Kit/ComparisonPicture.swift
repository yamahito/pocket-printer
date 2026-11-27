import CoreGraphics

/// A gradient and a picture for comparing styles on paper. Everything is in the same place
/// whatever the style, and a label says how it was made.
public enum ComparisonPicture {
    static let labelRows = 0..<36
    static let gradientRows = 36..<84
    static let pictureRows = 92..<220
    private static let height = 228
    static let labelSize: CGFloat = 24
    static let labelMinimumSize: CGFloat = 14

    static let gradient = GreyImage(
        width: MonochromeImage.width, height: gradientRows.count,
        pixels: (0..<MonochromeImage.width * gradientRows.count).map {
            UInt8(255 - ($0 % MonochromeImage.width) * 255 / (MonochromeImage.width - 1))
        })

    /// A lit ball and its shadow, with a light sky, a mid-grey floor and a dark block.
    static let picture: GreyImage = {
        let width = MonochromeImage.width
        var image = GreyImage(width: width, height: pictureRows.count,
                              pixels: Array(repeating: 255, count: width * pictureRows.count))
        for y in 0..<pictureRows.count {
            for x in 0..<width {
                var grey = y < 80 ? 250 - Double(y) * 0.5 : 170 - Double(y - 80)
                // Shadow.
                let sx = (Double(x) - 165) / 75, sy = (Double(y) - 108) / 12
                let shadow = max(0, 1 - (sx * sx + sy * sy).squareRoot())
                grey *= 1 - 0.8 * shadow
                // Ball, lit from the top left.
                let bx = (Double(x) - 130) / 54, by = (Double(y) - 58) / 54
                let r2 = bx * bx + by * by
                if r2 <= 1 {
                    let light = -0.5 * bx - 0.6 * by + 0.62 * (1 - r2).squareRoot()
                    grey = 18 + 237 * min(1, max(0, light))
                }
                // Dark block, with a lighter side.
                if (260..<340).contains(x), (30..<110).contains(y) { grey = x < 310 ? 20 : 130 }
                image[x, y] = UInt8(min(255, max(0, grey)))
            }
        }
        return image
    }()

    static func label(mode: DitherMode, tone: Tone) -> String {
        func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }
        return "\(mode.shortLabel) · brightness \(signed(tone.brightness)) · contrast \(signed(tone.contrast))"
    }

    static func make(mode: DitherMode, tone: Tone) -> MonochromeImage {
        var image = MonochromeImage(height: height)
        func place(_ pixels: [Bool], _ rows: Range<Int>) {
            for (index, black) in pixels.enumerated() where black {
                image[index % MonochromeImage.width, rows.lowerBound + index / MonochromeImage.width] = true
            }
        }
        let text = StripText.draw(label(mode: mode, tone: tone), size: labelSize, minimumSize: labelMinimumSize, height: labelRows.count)
        place(Dither.apply(.threshold, to: text), labelRows)
        place(Dither.apply(mode, to: tone.apply(to: gradient)), gradientRows)
        place(Dither.apply(mode, to: tone.apply(to: picture)), pictureRows)
        return image
    }

    /// Blank rows between one style and the next.
    static let styleGap = 24

    /// The comparison picture once in every style, in menu order, for Print Style Comparison.
    public static func everyStyle(tone: Tone) -> MonochromeImage {
        MonochromeImage.stacked(DitherMode.allCases.map { make(mode: $0, tone: tone) }, gap: styleGap)
    }
}
