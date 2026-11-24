/// The same gradient and picture as two separate prints, to compare real 1-bit printing with
/// greyscale fairly: each is a job of its own, and everything is in the same place on the paper.
public enum ComparisonPrint: CaseIterable, Equatable, Sendable {
    /// Today's Photo style, sent as 1 bit per pixel.
    case oneBit
    /// Dithered between white, shade 12 and black, sent as greyscale.
    case threeShades

    public var label: String {
        switch self {
        case .oneBit: "1-bit"
        case .threeShades: "C (0, 12, 15)"
        }
    }

    static let labelRows = 0..<36
    static let gradientRows = 36..<84
    static let pictureRows = 92..<220
    private static let height = 228

    static let gradient = GreyImage(
        width: ShadeImage.width, height: gradientRows.count,
        pixels: (0..<ShadeImage.width * gradientRows.count).map {
            UInt8(255 - ($0 % ShadeImage.width) * 255 / (ShadeImage.width - 1))
        })

    /// A lit ball and its shadow, with a light sky, a mid-grey floor and a dark block.
    static let picture: GreyImage = {
        let width = ShadeImage.width
        var image = GreyImage(width: width, height: pictureRows.count, pixels: Array(repeating: 255, count: width * pictureRows.count))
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

    public func make() -> PrintImage {
        let label = StripText.draw([(label, 24, 100)], height: Self.labelRows.count)
        let parts = [(label, Self.labelRows), (Self.gradient, Self.gradientRows), (Self.picture, Self.pictureRows)]
        /// Calls `set` for each pixel of each part, with the part's pixels rendered.
        func place<Pixel>(_ render: (GreyImage) -> [Pixel], _ set: (Int, Int, Pixel) -> Void) {
            for (index, (grey, rows)) in parts.enumerated() {
                // The label is plain black and white, whatever the rendering.
                let plain = GreyImage(width: grey.width, height: grey.height, pixels: grey.pixels.map { $0 < 128 ? 0 : 255 })
                let pixels = render(index == 0 ? plain : grey)
                for y in rows {
                    for x in 0..<grey.width { set(x, y, pixels[(y - rows.lowerBound) * grey.width + x]) }
                }
            }
        }
        switch self {
        case .oneBit:
            var image = MonochromeImage(height: Self.height)
            place({ Dither.apply(DitherMode.floydSteinberg, to: $0) }) { image[$0, $1] = $2 }
            return .monochrome(image)
        case .threeShades:
            var image = ShadeImage(height: Self.height)
            place({ Dither.apply(ShadePalette.threeShades, to: $0) }) { image[$0, $1] = $2 }
            return .greyscale(image)
        }
    }
}
